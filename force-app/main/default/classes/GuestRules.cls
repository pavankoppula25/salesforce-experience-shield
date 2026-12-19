/**
 * Turns what the org reader found into findings with a severity and the exact fix.
 *
 *  GS01 Critical  Guest user has API Enabled (lets scripts call Aura and GraphQL as the guest)
 *  GS02 High      Guest can read a sensitive object (Critical with View All)
 *  GS03 High      Guest can read sensitive fields (SSN, account numbers, balances...)
 *  GS04 Medium    Guest can create sensitive records
 *  GS05 Medium    External sharing default is not Private on a guest-readable sensitive object
 *  GS06 Medium    Self-registration is on (guest data can become a logged-in account)
 *  GS07 Medium    Guest Support API or Payments API is on
 *  GS08           Live test of the site's anonymous GraphQL endpoint (see GuestProbe)
 *  GS09 Low       Guest can read a non-sensitive object (confirm it is needed)
 */
public with sharing class GuestRules {
    public class Settings {
        public Set<String> sensitiveObjects = new Set<String>();
        public Pattern fieldPattern;
        public String apiVersion = '62.0';
    }

    public static final Set<String> FORM_OBJECTS = new Set<String>{ 'case', 'lead' };

    @TestVisible
    private static Settings settingsOverride;

    public static Settings settings() {
        if (settingsOverride != null) {
            return settingsOverride;
        }
        Settings s = new Settings();
        GuestShield_Setting__mdt d = GuestShield_Setting__mdt.getInstance('Default');
        String objects = d != null && String.isNotBlank(d.Sensitive_Objects__c)
            ? d.Sensitive_Objects__c
            : 'Account;Contact;Lead;Case;Opportunity;User;ContentVersion';
        for (String o : objects.split(';')) {
            if (String.isNotBlank(o)) {
                s.sensitiveObjects.add(o.trim().toLowerCase());
            }
        }
        String patternText = d != null && String.isNotBlank(d.Sensitive_Field_Pattern__c)
            ? d.Sensitive_Field_Pattern__c
            : '(?i)(ssn|birth|passport|account_?num|routing|card|income|balance|medical|password)';
        try {
            s.fieldPattern = Pattern.compile(patternText);
        } catch (Exception e) {
            s.fieldPattern = Pattern.compile('(?i)(ssn|birth|account_?num|card|balance)');
        }
        if (d != null && String.isNotBlank(d.Api_Version__c)) {
            s.apiVersion = d.Api_Version__c;
        }
        return s;
    }

    public static Boolean isSensitive(String objectName, Settings s) {
        return objectName != null && s.sensitiveObjects.contains(objectName.toLowerCase());
    }

    public static List<GuestModels.Finding> evaluate(GuestModels.OrgSnapshot snap, Settings s) {
        List<GuestModels.Finding> out = new List<GuestModels.Finding>();
        for (GuestModels.SiteInfo site : snap.sites) {
            String siteName = site.label == null ? site.name : site.label;
            String profile = site.guestProfileName == null ? 'the guest user profile' : '"' + site.guestProfileName + '"';

            if (site.apiEnabled) {
                out.add(new GuestModels.Finding('Critical', 'GS01', siteName,
                    'Guest user has API Enabled',
                    'Anonymous visitors to this site can call Salesforce APIs (Aura, GraphQL) as the guest user. This is the access attackers are using to pull data from public sites. Granted by: ' + site.apiEnabledBy + '.',
                    'Setup → Profiles → ' + profile + ' → System Permissions → uncheck API Enabled. Remove API Enabled from any permission set assigned to the guest user. Test the site in a sandbox first.',
                    null));
            }

            List<String> fieldList = site.sensitiveFields;
            for (GuestModels.ObjectAccess oa : site.objects) {
                Boolean sensitive = isSensitive(oa.objectName, s);
                if (oa.canRead && sensitive) {
                    out.add(new GuestModels.Finding(oa.viewAll ? 'Critical' : 'High', 'GS02', siteName,
                        'Guest can read ' + oa.objectName + (oa.viewAll ? ' with View All' : ''),
                        'Anonymous visitors can read ' + oa.objectName + ' records that are shared with the guest user' +
                            (oa.viewAll ? ', and View All exposes every record.' : '.') + ' Granted by: ' + oa.grantedBy + '.',
                        'Setup → Profiles → ' + profile + ' → Object Settings → ' + oa.objectName + ' → remove Read' +
                            (oa.viewAll ? ' and View All' : '') + ' unless the site truly needs it. Review guest sharing rules for this object.',
                        oa.objectName));
                } else if (oa.canRead) {
                    out.add(new GuestModels.Finding('Low', 'GS09', siteName,
                        'Guest can read ' + oa.objectName,
                        'Anonymous visitors can read ' + oa.objectName + ' records shared with the guest user. Granted by: ' + oa.grantedBy + '.',
                        'Confirm the site needs this. If not, remove Read on ' + oa.objectName + ' from ' + profile + '.',
                        oa.objectName));
                }
                if (oa.canCreate && sensitive && !FORM_OBJECTS.contains(oa.objectName.toLowerCase())) {
                    out.add(new GuestModels.Finding('Medium', 'GS04', siteName,
                        'Guest can create ' + oa.objectName + ' records',
                        'Anonymous visitors can create ' + oa.objectName + ' records. Attackers can use this to plant data or test what they can reach.',
                        'Remove Create on ' + oa.objectName + ' from ' + profile + ' unless a public form needs it.',
                        oa.objectName));
                }
                if (oa.canRead && sensitive && String.isNotBlank(oa.externalSharing) && oa.externalSharing != 'Private') {
                    out.add(new GuestModels.Finding('Medium', 'GS05', siteName,
                        'External sharing default for ' + oa.objectName + ' is ' + oa.externalSharing,
                        'Guests always get Private access, but logged-in portal users get the external default. If someone self-registers, they can see more ' + oa.objectName + ' records than intended.',
                        'Setup → Sharing Settings → set the Default External Access for ' + oa.objectName + ' to Private.',
                        oa.objectName));
                }
            }

            if (!fieldList.isEmpty()) {
                List<String> shown = new List<String>();
                for (Integer i = 0; i < fieldList.size() && i < 15; i++) {
                    shown.add(fieldList[i]);
                }
                out.add(new GuestModels.Finding('High', 'GS03', siteName,
                    'Guest can read ' + fieldList.size() + ' sensitive field' + (fieldList.size() == 1 ? '' : 's'),
                    'Field-level security lets anonymous visitors read: ' + String.join(shown, ', ') + (fieldList.size() > 15 ? ' and more' : '') + '.',
                    'Setup → Profiles → ' + profile + ' → Object Settings → remove Read access on these fields.',
                    null));
            }

            if (site.supportApi || site.paymentsApi) {
                out.add(new GuestModels.Finding('Medium', 'GS07', siteName,
                    'Guest ' + (site.supportApi && site.paymentsApi ? 'Support API and Payments API are' : (site.supportApi ? 'Support API is' : 'Payments API is')) + ' on',
                    'Unauthenticated visitors can call ' + (site.supportApi ? 'the Support API' : '') + (site.supportApi && site.paymentsApi ? ' and ' : '') + (site.paymentsApi ? 'the Payments API' : '') + ' on this site.',
                    'Setup → Sites → ' + siteName + ' → Edit → turn off the guest API options the site does not use.',
                    null));
            }
        }

        for (GuestModels.NetworkInfo n : snap.networks) {
            if (n.selfRegistration) {
                out.add(new GuestModels.Finding('Medium', 'GS06', n.name,
                    'Self-registration is on',
                    'Anyone can create a login on this Experience Cloud site. Salesforce warns that data exposed to guests can be used to self-register and turn a guest exposure into a logged-in session with more access.',
                    'Experience Builder → Administration → Login & Registration → turn off "Allow customers and partners to self-register" if the site does not need it.',
                    null));
            }
        }
        out.sort();
        return out;
    }

    /** 100 minus points per finding: Critical 25, High 10, Medium 4, Low 1. */
    public static Integer score(List<GuestModels.Finding> findings) {
        Integer points = 0;
        for (GuestModels.Finding f : findings) {
            switch on f.severity {
                when 'Critical' {
                    points += 25;
                }
                when 'High' {
                    points += 10;
                }
                when 'Medium' {
                    points += 4;
                }
                when 'Low' {
                    points += 1;
                }
            }
        }
        return Math.max(0, 100 - points);
    }

    public static String grade(Integer score) {
        return score >= 90 ? 'A' : score >= 80 ? 'B' : score >= 70 ? 'C' : score >= 60 ? 'D' : 'F';
    }
}
