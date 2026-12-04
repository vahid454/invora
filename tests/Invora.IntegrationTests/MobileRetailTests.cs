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
    public async Task MobileLedgerSummaryUsesAllMatchingAccountsAndReminderRespectsSafety()
    {
        await Id("/lenden/entries",new LenDenRequest(branch,customer,"Out",500,1,date,"","First loan"));
        await Id("/payments",new PaymentRequest(branch,customer,100,2,date,"","Received",[],AutoAllocate:true));
        var second=await Id("/customers",new PartyRequest("Other account","9000000099"));
        await Id("/lenden/entries",new LenDenRequest(branch,second,"Out",700,1,date,"","Other loan"));
        var summary=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/summary?branchId={branch}");
        Assert.Equal(2,summary.GetProperty("accounts").GetInt32());Assert.Equal(1100,summary.GetProperty("lenaHai").Amount());
        var filtered=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/summary?branchId={branch}&search=9000000002");
        Assert.Equal(1,filtered.GetProperty("accounts").GetInt32());Assert.Equal(400,filtered.GetProperty("lenaHai").Amount());
        var reminder=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts/{customer}/reminder?branchId={branch}");
        Assert.Contains("Smart Plaza",reminder.GetProperty("message").GetString());Assert.Contains("400.00",reminder.GetProperty("message").GetString());
        var flag=new HttpRequestMessage(HttpMethod.Put,$"/api/v1/customers/{customer}/safety") {Content=JsonContent.Create(new {branchId=branch,status="Blocked",reason="Owner review"})};
        flag.Headers.Add("Idempotency-Key",Guid.NewGuid().ToString());(await client.SendAsync(flag)).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.Conflict,(await client.GetAsync($"/api/v1/lenden/accounts/{customer}/reminder?branchId={branch}")).StatusCode);
        var retained=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts/{customer}?branchId={branch}");Assert.Equal(400,retained.GetProperty("netBalance").Amount());
    }

    [Fact]
    public async Task MobileSaleCanLeavePromiseDateBlankAndKeepsOnlyUnpaidDownPayment()
    {
        await Purchase([new(cable,1,100)]);
        var request=new SaleRequest(branch,customer,date,null,false,[new(cable,1,200)],[new(20,1)],Finance:new("BAJAJ",CustomerDownPayment:50),CheckoutDiscount:10);
        var draft=await Document("/sales",request);var sale=await Document($"/sales/{draft.Id}/complete",new{});
        var detail=await client.GetFromJsonAsync<JsonElement>($"/api/v1/sales/{sale.Id}");
        Assert.Equal(190,sale.Total);Assert.Equal(20,detail.GetProperty("outstanding").Amount());Assert.Equal(150,detail.GetProperty("financeAssigned").Amount());
    }

    [Fact]
    public async Task ReturnAndActualRefundCommitTogetherAtOriginalDiscountedPriceAndRetryOnce()
    {
        await Purchase([new(cable,1,100)]);
        var draft=await Document("/sales",new SaleRequest(branch,customer,date,null,false,[new(cable,1,200)],[new(180,1)],CheckoutDiscount:20));
        var sale=await Document($"/sales/{draft.Id}/complete",new{});
        var detail=await client.GetFromJsonAsync<JsonElement>($"/api/v1/sales/{sale.Id}");var item=detail.GetProperty("items")[0].GetProperty("id").GetGuid();
        var request=new ReturnRequest("Customer return",date,[new(item,1,"Restock")],Refund:new(180,2));var key=Guid.NewGuid().ToString();
        var note=await Document($"/sales/{sale.Id}/returns",request,key);Assert.Equal(180,note.Total);Assert.Equal(note,await Document($"/sales/{sale.Id}/returns",request,key));
        var account=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts/{customer}?branchId={branch}");Assert.Equal(0,account.GetProperty("netBalance").Amount());
        await using var scope=factory.Services.CreateAsyncScope();var db=scope.ServiceProvider.GetRequiredService<InvoraDbContext>();
        Assert.Single(await db.Set<SaleReturn>().ToArrayAsync());var refund=Assert.Single(await db.Set<Payment>().Where(x=>x.Direction=="Out").ToArrayAsync());Assert.Equal(180,refund.Amount);Assert.Equal(PaymentMethod.Upi,refund.Method);
        Assert.Equal(1,(await db.Set<StockBalance>().SingleAsync(x=>x.ProductVariantId==cable)).Quantity);
    }

    [Fact]
    public async Task ExcessReturnRefundRollsBackCreditNoteInventoryAndPaymentTogether()
    {
        await Purchase([new(cable,1,100)]);var sale=await Sale(null,paid:200);
        var detail=await client.GetFromJsonAsync<JsonElement>($"/api/v1/sales/{sale.Id}");var item=detail.GetProperty("items")[0].GetProperty("id").GetGuid();
        var response=await Post($"/sales/{sale.Id}/returns",new ReturnRequest("Invalid refund",date,[new(item,1,"Restock")],Refund:new(201,1)));
        Assert.Equal(HttpStatusCode.Conflict,response.StatusCode);
        await using var scope=factory.Services.CreateAsyncScope();var db=scope.ServiceProvider.GetRequiredService<InvoraDbContext>();
        Assert.Empty(await db.Set<SaleReturn>().ToArrayAsync());Assert.Empty(await db.Set<Payment>().Where(x=>x.Direction=="Out").ToArrayAsync());Assert.Equal(0,(await db.Set<StockBalance>().SingleAsync(x=>x.ProductVariantId==cable)).Quantity);
    }
}
