/**
 * Apex for the GuestShield AI console.
 */
public with sharing class GuestShieldController {
    public class ScanRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public Datetime ranAt;
        @AuraEnabled public Integer score;
        @AuraEnabled public String grade;
        @AuraEnabled public Integer critical;
        @AuraEnabled public Integer high;
        @AuraEnabled public String runBy;
    }

    @AuraEnabled
    public static GuestScanner.ScanResult runScan() {
        try {
            return GuestScanner.run('Console');
        } catch (Exception e) {
            throw new AuraHandledException('Scan failed: ' + e.getMessage() + '. The running user needs View Setup and Configuration.');
        }
    }

    @AuraEnabled
    public static GuestProbe.Result runLiveTest(String siteName, String baseUrl) {
        GuestRules.Settings s = GuestRules.settings();
        List<String> objects = new List<String>();
        Map<String, Schema.SObjectType> described = Schema.getGlobalDescribe();
        for (String o : s.sensitiveObjects) {
            // Only test objects that exist in this org, using their exact API name.
            if (described.containsKey(o)) {
                objects.add(described.get(o).getDescribe().getName());
            }
        }
        objects.sort();
        GuestProbe.Result r = GuestProbe.run(siteName, baseUrl, objects, s.apiVersion);
        List<GuestModels.Finding> findings = GuestProbe.toFindings(r, s);
        if (!findings.isEmpty()) {
            GuestScanner.ScanResult scan = GuestScanner.build(findings, 1);
            scan.summary = 'Live test of ' + siteName + ': ' + r.message;
            GuestScanner.save(scan, 'Live Test');
        }
        return r;
    }

    @AuraEnabled
    public static List<ScanRow> history() {
        List<ScanRow> rows = new List<ScanRow>();
        for (Guest_Scan__c s : [
            SELECT Id, Name, CreatedDate, Score__c, Grade__c, Critical__c, High__c, Trigger__c
            FROM Guest_Scan__c
            WITH USER_MODE
            ORDER BY CreatedDate DESC
            LIMIT 50
        ]) {
            ScanRow r = new ScanRow();
            r.id = s.Id;
            r.name = s.Name;
            r.ranAt = s.CreatedDate;
            r.score = s.Score__c == null ? null : s.Score__c.intValue();
            r.grade = s.Grade__c;
            r.critical = s.Critical__c == null ? 0 : s.Critical__c.intValue();
            r.high = s.High__c == null ? 0 : s.High__c.intValue();
            r.runBy = s.Trigger__c;
            rows.add(r);
        }
        return rows;
    }

    @AuraEnabled
    public static Id scheduleWeekly() {
        try {
            return GuestScanJob.scheduleWeekly();
        } catch (Exception e) {
            throw new AuraHandledException('Could not schedule the scan: ' + e.getMessage());
        }
    }
}
