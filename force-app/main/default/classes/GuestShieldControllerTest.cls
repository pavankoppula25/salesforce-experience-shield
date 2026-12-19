@IsTest
private class GuestShieldControllerTest {
    @IsTest
    static void scanSavesFindings() {
        GuestOrgReader.snapshotOverride = GuestShieldTestData.leakySnapshot();
        GuestScanner.ScanResult r = GuestShieldController.runScan();
        Assert.isNotNull(r.scanId);
        Assert.isTrue(r.critical >= 2);
        Assert.areEqual('F', r.grade);
        Assert.isTrue(r.summary.contains('Fix first'));
        Assert.areEqual(r.findings.size(), [SELECT COUNT() FROM Guest_Finding__c WHERE Guest_Scan__c = :r.scanId]);
        Guest_Scan__c scan = [SELECT Score__c, Trigger__c, Sites_Scanned__c FROM Guest_Scan__c WHERE Id = :r.scanId];
        Assert.areEqual('Console', scan.Trigger__c);
        Assert.areEqual(1, scan.Sites_Scanned__c);

        List<GuestShieldController.ScanRow> rows = GuestShieldController.history();
        Assert.areEqual(1, rows.size());
        Assert.areEqual(r.score, rows[0].score);
    }

    @IsTest
    static void cleanAndEmptyOrgs() {
        GuestOrgReader.snapshotOverride = GuestShieldTestData.cleanSnapshot();
        GuestScanner.ScanResult clean = GuestShieldController.runScan();
        Assert.areEqual(100, clean.score);
        Assert.isTrue(clean.summary.contains('No critical or high'));

        GuestOrgReader.snapshotOverride = new GuestModels.OrgSnapshot();
        Assert.isTrue(GuestShieldController.runScan().summary.contains('No active public sites'));
    }

    @IsTest
    static void liveTestSavesAScan() {
        GuestProbe.allowedHostsOverride = new Set<String>{ 'acme.my.site.com' };
        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(200, '{"data":{"uiapi":{"query":{"OBJ":{"totalCount":7}}}}}'));
        System.Test.startTest();
        GuestProbe.Result r = GuestShieldController.runLiveTest('Customer Help', 'https://acme.my.site.com/help');
        System.Test.stopTest();
        Assert.isTrue(r.publicApiOpen);
        Assert.isFalse(r.objects.isEmpty());
        Guest_Scan__c scan = [SELECT Trigger__c, Critical__c FROM Guest_Scan__c LIMIT 1];
        Assert.areEqual('Live Test', scan.Trigger__c);
        Assert.areEqual(1, scan.Critical__c);
    }

    @IsTest
    static void agentActionSummarizes() {
        GuestOrgReader.snapshotOverride = GuestShieldTestData.leakySnapshot();
        GuestExposureAction.Response res = GuestExposureAction.check()[0];
        Assert.isTrue(res.critical >= 2);
        Assert.isTrue(res.summary.contains('1. Critical'));
        Assert.isTrue(res.summary.contains('Fix:'));
    }

    @IsTest
    static void weeklyJobSchedulesAndAlerts() {
        GuestOrgReader.snapshotOverride = GuestShieldTestData.leakySnapshot();
        System.Test.startTest();
        Id jobId = GuestShieldController.scheduleWeekly();
        new GuestScanJob().execute(null);
        System.Test.stopTest();
        Assert.areEqual('0 0 6 ? * MON', [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId].CronExpression);
        Assert.areEqual(1, [SELECT COUNT() FROM Guest_Scan__c WHERE Trigger__c = 'Scheduled']);
        Assert.isTrue(GuestScanJob.notificationsSent <= 1);
    }

    @IsTest
    static void readerRunsAgainstTheRealOrg() {
        GuestModels.OrgSnapshot snap = GuestOrgReader.read(GuestRules.settings());
        Assert.isNotNull(snap);
        Assert.isNotNull(snap.sites);
    }
}
