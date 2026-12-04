using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Invora.Contracts.Retail;
using Invora.Domain.Modules.Retail;
using Invora.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
namespace Invora.IntegrationTests;
public sealed partial class RetailApiTests
{
    [Fact]
    public async Task ReceivingExistingModelKeepsSkuAndCapturesEachPhonesConfiguration()
    {
        var product=(await client.GetFromJsonAsync<ProductView>($"/api/v1/products/{phone}"))!;
        var basis=new ProductRequest(product.Name,product.Brand,product.Category,product.Hsn,product.TaxRateId,product.Sku,product.Barcode,product.Ram,product.Storage,product.Color,true,product.SellingPrice,product.Mrp);
        var rows=new[]{new DeviceStockLine(new("500000000001111"),"8GB","128GB","Blue",1000,3000,3500),new DeviceStockLine(new("500000000001112"),"12GB","256GB","Red",1200,3300,3500)};
        var request=new ProductPurchaseRequest(basis,2,1000,rows,phone);var key=Guid.NewGuid().ToString();
        var response=await Post("/products/for-purchase",request,key);response.EnsureSuccessStatusCode();var prepared=(await response.Content.ReadFromJsonAsync<PreparedPurchaseLine[]>())!;
        Assert.Equal(2,prepared.Sum(x=>x.Quantity));Assert.Equal(2,prepared.Select(x=>x.Product.Id).Distinct().Count());
        var replay=await Post("/products/for-purchase",request,key);replay.EnsureSuccessStatusCode();Assert.Equal(await response.Content.ReadAsStringAsync(),await replay.Content.ReadAsStringAsync());
        await Purchase(prepared.Select(x=>new PurchaseLineRequest(x.Product.Id,x.Quantity,x.UnitCost,Devices:x.Devices)).ToArray());
        await using var scope=factory.Services.CreateAsyncScope();var db=scope.ServiceProvider.GetRequiredService<InvoraDbContext>();
        Assert.Equal(2,await db.Set<StockUnit>().CountAsync());Assert.Equal(1,await db.Set<ProductModel>().CountAsync(x=>x.Id==product.ProductModelId));
        Assert.Equal(1,await db.Set<ProductVariant>().CountAsync(x=>x.Sku==product.Sku));
        Assert.Equal(HttpStatusCode.Conflict,(await Post("/products/for-purchase",request)).StatusCode);
    }
    [Fact]
    public async Task DraftRecoveryReturnsOriginalMoneyAndCannotReadAnotherShopsDocument()
    {
        await Purchase([new(cable,2,100)]);
        var body=new SaleRequest(branch,customer,date,null,false,[new(cable,1,200)],[new(20,2)],Finance:new("BAJAJ",CustomerDownPayment:50),CheckoutDiscount:10);
        var sale=await Document("/sales",body);
        var saved=(await client.GetFromJsonAsync<SaleRequest>($"/api/v1/sales/{sale.Id}/draft"))!;
        Assert.Equal(10,saved.CheckoutDiscount);Assert.Equal(20,saved.Payments[0].Amount);Assert.Equal(50,saved.Finance!.CustomerDownPayment);
        Assert.Equal(HttpStatusCode.NotFound,(await client.GetAsync($"/api/v1/sales/{Guid.NewGuid()}/draft")).StatusCode);
        await Document($"/sales/{sale.Id}/complete",new{});
        Assert.Equal(HttpStatusCode.BadRequest,(await client.GetAsync($"/api/v1/sales/{sale.Id}/draft")).StatusCode);
        var purchaseBody=new PurchaseRequest(branch,supplier,"RECOVER-DRAFT",date,[new(cable,2,125)]);var purchase=await Document("/purchases",purchaseBody);
        var recovered=(await client.GetFromJsonAsync<PurchaseRequest>($"/api/v1/purchases/{purchase.Id}/draft"))!;Assert.Equal("RECOVER-DRAFT",recovered.SupplierInvoice);Assert.Equal(125,recovered.Items[0].UnitCost);
    }
    [Fact]
    public async Task UsedPhonePageSearchesIdentityAndHonoursPagination()
    {
        for(var i=0;i<3;i++)await Id("/device-acquisitions",new AcquisitionRequest(branch,customer,null,new DeviceCapture((500000000002001L+i).ToString()),1000+i,1,"Used","Inspection",90,0,OldDevice:new("Old phone "+i,"Oppo","8GB","128GB","Blue")));
        var page=await client.GetFromJsonAsync<JsonElement>($"/api/v1/used-devices/page?branchId={branch}&page=2&pageSize=2");Assert.Equal(3,page.GetProperty("totalItems").GetInt64());Assert.Single(page.GetProperty("items").EnumerateArray());
        var filtered=await client.GetFromJsonAsync<JsonElement>($"/api/v1/used-devices/page?branchId={branch}&search=500000000002002");Assert.Equal(1,filtered.GetProperty("totalItems").GetInt64());
        Assert.Equal(HttpStatusCode.NotFound,(await client.GetAsync($"/api/v1/used-devices/page?branchId={Guid.NewGuid()}")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest,(await client.GetAsync($"/api/v1/used-devices/page?branchId={branch}&pageSize=1000")).StatusCode);
    }
}
