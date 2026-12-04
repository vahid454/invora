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
    public async Task LedgerAndExportDateFiltersUseRemainingBorrowingNotSettledOldHistory()
    {
        var oldDate=new DateOnly(2024,1,1);var newDate=new DateOnly(2025,6,6);
        await Id("/lenden/entries",new LenDenRequest(branch,customer,"Out",500,1,oldDate,"OLD","Old loan"));
        await Id("/payments",new PaymentRequest(branch,customer,500,1,oldDate.AddDays(10),"PAID","Received",[],AutoAllocate:true));
        await Id("/lenden/entries",new LenDenRequest(branch,customer,"Out",700,1,newDate,"NEW","New loan"));
        await Id("/payments",new PaymentRequest(branch,customer,100,1,newDate.AddDays(1),"PART","Partial",[],AutoAllocate:true));
        var rows=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts?branchId={branch}&sortBy=originalDate&originalFrom=2025-01-01");
        var account=Assert.Single(rows.GetProperty("items").EnumerateArray());Assert.Equal("2025-06-06",account.GetProperty("firstOriginalDate").GetString());Assert.Equal(600,account.GetProperty("netBalance").Amount());
        var origin=Assert.Single(account.GetProperty("origins").EnumerateArray());Assert.Equal(600,origin.GetProperty("outstanding").Amount());
        var summary=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/summary?branchId={branch}&originalFrom=2025-01-01");Assert.Equal(600,summary.GetProperty("lenaHai").Amount());
        var csv=await client.GetStringAsync($"/api/v1/lenden/accounts/export?branchId={branch}&originalFrom=2025-01-01");Assert.Contains("06 Jun 2025",csv);Assert.DoesNotContain("01 Jan 2024",csv);
        var oldOnly=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts?branchId={branch}&originalTo=2024-12-31");Assert.Empty(oldOnly.GetProperty("items").EnumerateArray());
        // A finance credit belongs to its invoice; it must not settle an older loan.
        await Purchase([new(cable,1,100)]);var draft=await Document("/sales",new SaleRequest(branch,customer,date,null,false,[new(cable,1,200)],[],Finance:new("BAJAJ",CustomerDownPayment:0)));await Document($"/sales/{draft.Id}/complete",new{});
        var retained=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts/{customer}?branchId={branch}");Assert.Equal(600,retained.GetProperty("netBalance").Amount());Assert.Equal("2025-06-06",retained.GetProperty("firstOriginalDate").GetString());
    }
    [Fact]
    public async Task SettledHistoricalInvoicesDoNotBlockTheActiveLedgerOrItsExport()
    {
        await Id("/lenden/entries",new LenDenRequest(branch,customer,"Out",100,1,date,"ACTIVE","Current loan"));
        // A large closed archive is unrelated to the outstanding loan. Seed it
        // directly in this disposable database to exercise the read boundary.
        await using(var scope=factory.Services.CreateAsyncScope()){
            var db=scope.ServiceProvider.GetRequiredService<InvoraDbContext>();var actor=await db.StaffUsers.Where(x=>x.IsOwner).Select(x=>x.Id).SingleAsync();
            db.AddRange(Enumerable.Range(1,20001).Select(i=>new Sale{BranchId=branch,CustomerId=customer,ActorId=actor,Number="HISTORY-"+i.ToString("D6"),BusinessDate=date.AddYears(-1),Status="Completed",Total=0}));await db.SaveChangesAsync();
        }
        var result=await client.GetFromJsonAsync<JsonElement>($"/api/v1/lenden/accounts?branchId={branch}");
        var row=Assert.Single(result.GetProperty("items").EnumerateArray());Assert.Equal(100,row.GetProperty("netBalance").Amount());Assert.Equal(date.ToString("yyyy-MM-dd"),row.GetProperty("firstOriginalDate").GetString());
        var csv=await client.GetStringAsync($"/api/v1/lenden/accounts/export?branchId={branch}");Assert.Contains("100.00",csv);Assert.DoesNotContain("HISTORY-",csv);
    }

}
