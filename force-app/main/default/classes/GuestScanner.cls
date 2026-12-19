/**
 * Runs the guest exposure checks and saves the scan with its findings.
 */
public with sharing class GuestScanner {
    public class ScanResult {
        @AuraEnabled public Id scanId;
        @AuraEnabled public Integer score;
        @AuraEnabled public String grade;
        @AuraEnabled public Integer critical = 0;
        @AuraEnabled public Integer high = 0;
        @AuraEnabled public Integer medium = 0;
        @AuraEnabled public Integer low = 0;
        @AuraEnabled public Integer sitesScanned = 0;
        @AuraEnabled public String summary;
        @AuraEnabled public List<GuestModels.Finding> findings = new List<GuestModels.Finding>();
        @AuraEnabled public List<GuestModels.SiteInfo> sites = new List<GuestModels.SiteInfo>();
        @AuraEnabled public List<String> warnings = new List<String>();
    }

    public static ScanResult run(String runBy) {
        GuestRules.Settings settings = GuestRules.settings();
        GuestModels.OrgSnapshot snap = GuestOrgReader.read(settings);
        ScanResult r = build(GuestRules.evaluate(snap, settings), snap.sites.size());
        r.sites = snap.sites;
        r.warnings = snap.warnings;
        r.scanId = save(r, runBy);
        return r;
    }

    public static ScanResult build(List<GuestModels.Finding> findings, Integer sitesScanned) {
        ScanResult r = new ScanResult();
        r.findings = findings;
        r.sitesScanned = sitesScanned;
        for (GuestModels.Finding f : findings) {
            switch on f.severity {
                when 'Critical' {
                    r.critical++;
                }
                when 'High' {
                    r.high++;
                }
                when 'Medium' {
                    r.medium++;
                }
                when 'Low' {
                    r.low++;
                }
            }
        }
        r.score = GuestRules.score(findings);
        r.grade = GuestRules.grade(r.score);
        r.summary = summarize(r);
        return r;
    }

    public static String summarize(ScanResult r) {
        if (r.sitesScanned == 0) {
            return 'No active public sites with a guest user were found, so anonymous visitors have no way in.';
        }
        String s = 'Scanned ' + r.sitesScanned + ' public site' + (r.sitesScanned == 1 ? '' : 's') + '. Score ' + r.score + '/100 (' + r.grade + '). ';
        if (r.critical + r.high == 0) {
            return s + 'No critical or high guest exposure found.';
        }
        s += r.critical + ' critical and ' + r.high + ' high finding' + (r.critical + r.high == 1 ? '' : 's') + '.';
        if (!r.findings.isEmpty()) {
            s += ' Fix first: ' + r.findings[0].title + ' on ' + r.findings[0].siteName + '.';
        }
        return s;
    }

    public static Id save(ScanResult r, String runBy) {
        Guest_Scan__c scan = new Guest_Scan__c(
            Score__c = r.score,
            Grade__c = r.grade,
            Critical__c = r.critical,
            High__c = r.high,
            Medium__c = r.medium,
            Low__c = r.low,
            Sites_Scanned__c = r.sitesScanned,
            Trigger__c = runBy,
            Summary__c = r.summary
        );
        insert scan;
        List<Guest_Finding__c> rows = new List<Guest_Finding__c>();
        for (GuestModels.Finding f : r.findings) {
            rows.add(toRecord(scan.Id, f));
        }
        insert rows;
        return scan.Id;
    }

    public static Guest_Finding__c toRecord(Id scanId, GuestModels.Finding f) {
        return new Guest_Finding__c(
            Guest_Scan__c = scanId,
            Severity__c = f.severity,
            Check_Code__c = f.checkCode,
            Site_Name__c = f.siteName == null ? null : f.siteName.left(255),
            Title__c = f.title == null ? null : f.title.left(255),
            Detail__c = f.detail,
            Fix__c = f.fix,
            Object_Name__c = f.objectName
        );
    }
}
