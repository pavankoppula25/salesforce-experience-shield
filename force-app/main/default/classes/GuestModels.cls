/**
 * Plain data shapes shared by the GuestShield AI reader, rules, scanner and console.
 */
public with sharing class GuestModels {
    public class ObjectAccess {
        @AuraEnabled public String objectName;
        @AuraEnabled public Boolean canRead = false;
        @AuraEnabled public Boolean canCreate = false;
        @AuraEnabled public Boolean canEdit = false;
        @AuraEnabled public Boolean viewAll = false;
        @AuraEnabled public String grantedBy;
        @AuraEnabled public String externalSharing;
    }

    public class SiteInfo {
        @AuraEnabled public Id siteId;
        @AuraEnabled public String name;
        @AuraEnabled public String label;
        @AuraEnabled public String siteType;
        @AuraEnabled public String baseUrl;
        @AuraEnabled public Id guestUserId;
        @AuraEnabled public String guestProfileName;
        @AuraEnabled public Boolean apiEnabled = false;
        @AuraEnabled public String apiEnabledBy;
        @AuraEnabled public Boolean supportApi = false;
        @AuraEnabled public Boolean paymentsApi = false;
        @AuraEnabled public List<ObjectAccess> objects = new List<ObjectAccess>();
        @AuraEnabled public List<String> sensitiveFields = new List<String>();
    }

    public class NetworkInfo {
        @AuraEnabled public String name;
        @AuraEnabled public Boolean selfRegistration = false;
    }

    public class OrgSnapshot {
        public List<SiteInfo> sites = new List<SiteInfo>();
        public List<NetworkInfo> networks = new List<NetworkInfo>();
        public List<String> warnings = new List<String>();
    }

    public class Finding implements Comparable {
        @AuraEnabled public String severity;
        @AuraEnabled public String checkCode;
        @AuraEnabled public String siteName;
        @AuraEnabled public String title;
        @AuraEnabled public String detail;
        @AuraEnabled public String fix;
        @AuraEnabled public String objectName;

        public Finding(String severity, String checkCode, String siteName, String title, String detail, String fix, String objectName) {
            this.severity = severity;
            this.checkCode = checkCode;
            this.siteName = siteName;
            this.title = title;
            this.detail = detail;
            this.fix = fix;
            this.objectName = objectName;
        }

        public Integer compareTo(Object other) {
            Finding o = (Finding) other;
            Integer diff = rank(severity) - rank(o.severity);
            if (diff != 0) {
                return diff;
            }
            return (siteName == null ? '' : siteName).compareTo(o.siteName == null ? '' : o.siteName);
        }
    }

    public static Integer rank(String severity) {
        switch on severity {
            when 'Critical' {
                return 0;
            }
            when 'High' {
                return 1;
            }
            when 'Medium' {
                return 2;
            }
            when 'Low' {
                return 3;
            }
            when else {
                return 4;
            }
        }
    }
}
