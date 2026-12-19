@IsTest
public class GuestShieldTestData {
    public static GuestModels.ObjectAccess access(String objectName, Boolean read, Boolean create, Boolean viewAll, String sharing) {
        GuestModels.ObjectAccess oa = new GuestModels.ObjectAccess();
        oa.objectName = objectName;
        oa.canRead = read;
        oa.canCreate = create;
        oa.viewAll = viewAll;
        oa.grantedBy = 'guest profile';
        oa.externalSharing = sharing;
        return oa;
    }

    /** A badly configured site that trips every check. */
    public static GuestModels.OrgSnapshot leakySnapshot() {
        GuestModels.OrgSnapshot snap = new GuestModels.OrgSnapshot();
        GuestModels.SiteInfo site = new GuestModels.SiteInfo();
        site.name = 'Customer_Help';
        site.label = 'Customer Help';
        site.guestProfileName = 'Customer Help Profile';
        site.baseUrl = 'https://acme.my.site.com/help';
        site.apiEnabled = true;
        site.apiEnabledBy = 'guest profile';
        site.supportApi = true;
        site.objects = new List<GuestModels.ObjectAccess>{
            access('Contact', true, false, true, 'Read'),
            access('Account', true, true, false, 'Private'),
            access('Case', true, true, false, 'Private'),
            access('Knowledge__kav', true, false, false, 'Read')
        };
        site.sensitiveFields = new List<String>{ 'Contact.Birthdate', 'Contact.SSN__c' };
        snap.sites.add(site);
        GuestModels.NetworkInfo n = new GuestModels.NetworkInfo();
        n.name = 'Customer Help';
        n.selfRegistration = true;
        snap.networks.add(n);
        return snap;
    }

    public static GuestModels.OrgSnapshot cleanSnapshot() {
        GuestModels.OrgSnapshot snap = new GuestModels.OrgSnapshot();
        GuestModels.SiteInfo site = new GuestModels.SiteInfo();
        site.name = 'Public_Info';
        site.label = 'Public Info';
        snap.sites.add(site);
        return snap;
    }

    public class GraphQLMock implements HttpCalloutMock {
        public Integer status;
        public String body;
        public Boolean throwUnauthorized = false;
        public Integer calls = 0;
        public GraphQLMock(Integer status, String body) {
            this.status = status;
            this.body = body;
        }
        public HttpResponse respond(HttpRequest req) {
            calls++;
            if (throwUnauthorized) {
                throw new CalloutException('Unauthorized endpoint, please check Setup->Security->Remote site settings.');
            }
            HttpResponse res = new HttpResponse();
            res.setStatusCode(status);
            String objectName = req.getBody().substringBetween('query { ', '(first');
            res.setBody(body == null ? '' : body.replace('OBJ', objectName == null ? '' : objectName.trim()));
            return res;
        }
    }
}
