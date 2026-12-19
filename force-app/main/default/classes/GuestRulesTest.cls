@IsTest
private class GuestRulesTest {
    private static Map<String, List<GuestModels.Finding>> byCode(List<GuestModels.Finding> findings) {
        Map<String, List<GuestModels.Finding>> m = new Map<String, List<GuestModels.Finding>>();
        for (GuestModels.Finding f : findings) {
            if (!m.containsKey(f.checkCode)) {
                m.put(f.checkCode, new List<GuestModels.Finding>());
            }
            m.get(f.checkCode).add(f);
        }
        return m;
    }

    @IsTest
    static void flagsEveryProblem() {
        List<GuestModels.Finding> findings = GuestRules.evaluate(GuestShieldTestData.leakySnapshot(), GuestRules.settings());
        Map<String, List<GuestModels.Finding>> m = byCode(findings);

        Assert.areEqual('Critical', m.get('GS01')[0].severity, 'API Enabled');
        Assert.isTrue(m.get('GS01')[0].fix.contains('API Enabled'));

        Boolean contactCritical = false;
        Boolean accountHigh = false;
        for (GuestModels.Finding f : m.get('GS02')) {
            contactCritical = contactCritical || (f.objectName == 'Contact' && f.severity == 'Critical');
            accountHigh = accountHigh || (f.objectName == 'Account' && f.severity == 'High');
        }
        Assert.isTrue(contactCritical, 'View All on Contact is critical');
        Assert.isTrue(accountHigh, 'Read on Account is high');

        Assert.areEqual('High', m.get('GS03')[0].severity);
        Assert.isTrue(m.get('GS03')[0].detail.contains('Contact.SSN__c'));
        Assert.areEqual(1, m.get('GS04').size(), 'Create on Account is flagged, Case is a normal web form');
        Assert.areEqual('Contact', m.get('GS05')[0].objectName, 'External sharing Read on Contact');
        Assert.areEqual('Medium', m.get('GS06')[0].severity, 'Self-registration');
        Assert.isTrue(m.get('GS07')[0].title.contains('Support API'));
        Assert.areEqual('Low', m.get('GS09')[0].severity, 'Knowledge is not sensitive');

        Assert.areEqual('Critical', findings[0].severity, 'Most serious first');
        Assert.areEqual('Low', findings[findings.size() - 1].severity);
    }

    @IsTest
    static void cleanSiteHasNoFindings() {
        List<GuestModels.Finding> findings = GuestRules.evaluate(GuestShieldTestData.cleanSnapshot(), GuestRules.settings());
        Assert.areEqual(0, findings.size());
        Assert.areEqual(100, GuestRules.score(findings));
        Assert.areEqual('A', GuestRules.grade(100));
    }

    @IsTest
    static void scoresAndGrades() {
        List<GuestModels.Finding> f = new List<GuestModels.Finding>{
            new GuestModels.Finding('Critical', 'X', 's', 't', 'd', 'f', null),
            new GuestModels.Finding('High', 'X', 's', 't', 'd', 'f', null),
            new GuestModels.Finding('Medium', 'X', 's', 't', 'd', 'f', null),
            new GuestModels.Finding('Low', 'X', 's', 't', 'd', 'f', null),
            new GuestModels.Finding('Pass', 'X', 's', 't', 'd', 'f', null)
        };
        Assert.areEqual(60, GuestRules.score(f));
        Assert.areEqual('D', GuestRules.grade(60));
        Assert.areEqual('B', GuestRules.grade(85));
        Assert.areEqual('C', GuestRules.grade(72));
        Assert.areEqual('F', GuestRules.grade(10));
        for (Integer i = 0; i < 10; i++) {
            f.add(new GuestModels.Finding('Critical', 'X', 's', 't', 'd', 'f', null));
        }
        Assert.areEqual(0, GuestRules.score(f), 'Never below zero');
    }

    @IsTest
    static void settingsFromMetadata() {
        GuestRules.Settings s = GuestRules.settings();
        Assert.isTrue(GuestRules.isSensitive('contact', s));
        Assert.isTrue(GuestRules.isSensitive('Account', s));
        Assert.isFalse(GuestRules.isSensitive('Knowledge__kav', s));
        Assert.isTrue(s.fieldPattern.matcher('SSN__c').find());
        Assert.isFalse(s.fieldPattern.matcher('Description').find());
        Assert.isNotNull(s.apiVersion);
    }
}
