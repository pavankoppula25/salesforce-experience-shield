@IsTest
private class GuestProbeTest {
    private static final String BASE = 'https://acme.my.site.com/help';
    private static final List<String> OBJECTS = new List<String>{ 'Contact', 'Account' };

    private static void allow() {
        GuestProbe.allowedHostsOverride = new Set<String>{ 'acme.my.site.com' };
    }

    @IsTest
    static void closedSiteIsAPass() {
        allow();
        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(401, '[{"errorCode":"INSUFFICIENT_ACCESS"}]'));
        GuestProbe.Result r = GuestProbe.run('Help', BASE + '/s/', OBJECTS, '62.0');
        Assert.isTrue(r.ran);
        Assert.isFalse(r.publicApiOpen);
        Assert.isTrue(r.endpoint.startsWith(BASE + '/webruntime/api/services/data/v62.0/graphql?asGuest=true'), r.endpoint);
        List<GuestModels.Finding> f = GuestProbe.toFindings(r, GuestRules.settings());
        Assert.areEqual('Pass', f[0].severity);
    }

    @IsTest
    static void openSiteReturningRecordsIsCritical() {
        allow();
        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(200, '{"data":{"uiapi":{"query":{"OBJ":{"totalCount":1250}}}}}'));
        GuestProbe.Result r = GuestProbe.run('Help', BASE, OBJECTS, '62.0');
        Assert.isTrue(r.publicApiOpen);
        Assert.areEqual(2, r.objects.size());
        Assert.areEqual(1250, r.objects[0].count);
        Assert.isTrue(r.message.contains('2 of 2'));
        GuestModels.Finding f = GuestProbe.toFindings(r, GuestRules.settings())[0];
        Assert.areEqual('Critical', f.severity);
        Assert.isTrue(f.detail.contains('Contact (1250)'));
    }

    @IsTest
    static void openSiteWithNoRecordsIsMedium() {
        allow();
        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(200, '{"data":null,"errors":[{"message":"no access"}]}'));
        GuestProbe.Result r = GuestProbe.run('Help', BASE, OBJECTS, '62.0');
        Assert.isTrue(r.publicApiOpen);
        Assert.isFalse(r.objects[0].readable);
        Assert.areEqual('Medium', GuestProbe.toFindings(r, GuestRules.settings())[0].severity);
    }

    @IsTest
    static void refusesOtherOrgsAndBadUrls() {
        allow();
        GuestShieldTestData.GraphQLMock mock = new GuestShieldTestData.GraphQLMock(200, '{}');
        System.Test.setMock(HttpCalloutMock.class, mock);
        GuestProbe.Result other = GuestProbe.run('X', 'https://someone-else.my.site.com', OBJECTS, '62.0');
        Assert.isFalse(other.ran);
        Assert.isTrue(other.message.contains('own sites'));
        Assert.isFalse(GuestProbe.run('X', 'http://acme.my.site.com', OBJECTS, '62.0').ran, 'HTTPS only');
        Assert.isFalse(GuestProbe.run('X', 'https://acme.my.site.com?x=1', OBJECTS, '62.0').ran);
        Assert.isFalse(GuestProbe.run('X', null, OBJECTS, '62.0').ran);
        Assert.areEqual(0, mock.calls, 'No request is sent');
        Assert.areEqual(0, GuestProbe.toFindings(other, GuestRules.settings()).size());
    }

    @IsTest
    static void handlesMissingRemoteSiteAnd404() {
        allow();
        GuestShieldTestData.GraphQLMock mock = new GuestShieldTestData.GraphQLMock(200, '{}');
        mock.throwUnauthorized = true;
        System.Test.setMock(HttpCalloutMock.class, mock);
        Assert.isTrue(GuestProbe.run('Help', BASE, OBJECTS, '62.0').message.contains('Remote Site Setting'));

        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(404, ''));
        Assert.isTrue(GuestProbe.run('Help', BASE, OBJECTS, '62.0').message.contains('404'));

        System.Test.setMock(HttpCalloutMock.class, new GuestShieldTestData.GraphQLMock(500, ''));
        Assert.isTrue(GuestProbe.run('Help', BASE, OBJECTS, '62.0').message.contains('500'));
    }

    @IsTest
    static void parsesSafely() {
        Assert.isFalse(GuestProbe.parse('Contact', 'not json').readable);
        Assert.areEqual(0, GuestProbe.parse('Contact', '{"data":{"uiapi":{"query":{"Contact":{"totalCount":0}}}}}').count);
        Assert.isNull(GuestProbe.normalize('  '));
        Assert.areEqual(BASE, GuestProbe.normalize(BASE + '/'));
        Assert.isNotNull(GuestProbe.allowedHosts());
    }
}
