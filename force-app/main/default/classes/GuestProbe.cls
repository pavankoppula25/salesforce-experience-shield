/**
 * Live test: sends the same anonymous GraphQL request attackers send to an LWR site's
 * /webruntime/api/services/data/vXX.0/graphql endpoint, and reports what comes back.
 *
 * Safety:
 *  - Only asks for totalCount on each object. It never returns record data.
 *  - Only runs against this org's own site domains (DomainSite and the org's Experience Cloud
 *    and Salesforce Sites hostnames), so it can't be pointed at someone else's site.
 *  - Needs a Remote Site Setting for the site's domain.
 */
public with sharing class GuestProbe {
    public class ObjectResult {
        @AuraEnabled public String objectName;
        @AuraEnabled public Boolean readable = false;
        @AuraEnabled public Integer count;
    }

    public class Result {
        @AuraEnabled public String siteName;
        @AuraEnabled public String endpoint;
        @AuraEnabled public Integer statusCode;
        @AuraEnabled public Boolean publicApiOpen = false;
        @AuraEnabled public Boolean ran = false;
        @AuraEnabled public String message;
        @AuraEnabled public List<ObjectResult> objects = new List<ObjectResult>();
    }

    @TestVisible
    private static Set<String> allowedHostsOverride;

    public static Result run(String siteName, String baseUrl, List<String> objectNames, String apiVersion) {
        Result r = new Result();
        r.siteName = siteName;
        String base = normalize(baseUrl);
        if (base == null) {
            r.message = 'Enter the site URL starting with https://, for example https://yourdomain.my.site.com/support';
            return r;
        }
        String host = base.substringAfter('https://').substringBefore('/').toLowerCase();
        if (!allowedHosts().contains(host)) {
            r.message = 'The live test only runs against this org\'s own sites. ' + host + ' is not one of them.';
            return r;
        }
        r.endpoint = base + '/webruntime/api/services/data/v' + apiVersion + '/graphql?asGuest=true&language=en-US&htmlEncode=false';

        for (String objectName : objectNames) {
            if (!Pattern.matches('[A-Za-z][A-Za-z0-9_]*', objectName)) {
                continue;
            }
            HttpResponse res;
            try {
                res = send(r.endpoint, objectName);
            } catch (CalloutException e) {
                r.message = e.getMessage().containsIgnoreCase('Unauthorized endpoint')
                    ? 'Add a Remote Site Setting for https://' + host + ' (Setup → Remote Site Settings), then run the live test again.'
                    : 'The request failed: ' + e.getMessage();
                return r;
            }
            r.ran = true;
            r.statusCode = res.getStatusCode();
            if (res.getStatusCode() == 401 || res.getStatusCode() == 403) {
                r.publicApiOpen = false;
                r.message = 'Closed: the site rejected anonymous GraphQL requests (' + res.getStatusCode() + '). "Allow guest users to access public APIs" is off or the endpoint is protected.';
                return r;
            }
            if (res.getStatusCode() == 404) {
                r.message = 'No GraphQL endpoint at this URL (404). Aura sites do not use it, so rely on the guest permission checks. For an LWR site, check the URL.';
                return r;
            }
            if (res.getStatusCode() != 200) {
                r.message = 'Unexpected response ' + res.getStatusCode() + ' from the site.';
                return r;
            }
            r.publicApiOpen = true;
            r.objects.add(parse(objectName, res.getBody()));
        }
        if (r.publicApiOpen) {
            Integer readable = 0;
            for (ObjectResult o : r.objects) {
                if (o.readable) {
                    readable++;
                }
            }
            r.message = 'Open: the site answers anonymous GraphQL requests. ' +
                (readable == 0 ? 'None of the tested objects returned records.' : readable + ' of ' + r.objects.size() + ' tested objects returned records to an anonymous visitor.');
        }
        return r;
    }

    private static HttpResponse send(String endpoint, String objectName) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setTimeout(20000);
        req.setHeader('Content-Type', 'application/json');
        req.setBody(
            JSON.serialize(
                new Map<String, Object>{
                    'operationName' => 'gsProbe',
                    'query' => 'query gsProbe { uiapi { query { ' + objectName + '(first: 1) { totalCount } } } }'
                }
            )
        );
        return new Http().send(req);
    }

    @TestVisible
    private static ObjectResult parse(String objectName, String body) {
        ObjectResult o = new ObjectResult();
        o.objectName = objectName;
        try {
            Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(body);
            Map<String, Object> data = (Map<String, Object>) root.get('data');
            Map<String, Object> uiapi = data == null ? null : (Map<String, Object>) data.get('uiapi');
            Map<String, Object> query = uiapi == null ? null : (Map<String, Object>) uiapi.get('query');
            Map<String, Object> obj = query == null ? null : (Map<String, Object>) query.get(objectName);
            if (obj != null && obj.get('totalCount') != null) {
                o.count = Integer.valueOf(obj.get('totalCount'));
                o.readable = o.count > 0;
            }
        } catch (Exception e) {
            o.readable = false;
        }
        return o;
    }

    @TestVisible
    private static String normalize(String url) {
        if (String.isBlank(url)) {
            return null;
        }
        String u = url.trim();
        if (!u.startsWithIgnoreCase('https://') || u.contains('?') || u.contains(' ')) {
            return null;
        }
        while (u.endsWith('/')) {
            u = u.removeEnd('/');
        }
        if (u.endsWithIgnoreCase('/s')) {
            u = u.left(u.length() - 2);
        }
        return u;
    }

    public static Set<String> allowedHosts() {
        if (allowedHostsOverride != null) {
            return allowedHostsOverride;
        }
        Set<String> hosts = new Set<String>();
        try {
            for (SObject ds : Database.query('SELECT Domain.Domain FROM DomainSite LIMIT 500')) {
                SObject d = ds.getSObject('Domain');
                if (d != null && d.get('Domain') != null) {
                    hosts.add(((String) d.get('Domain')).toLowerCase());
                }
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'GuestShield AI: could not read DomainSite: ' + e.getMessage());
        }
        try {
            hosts.add(DomainCreator.getExperienceCloudSitesHostname().toLowerCase());
            hosts.add(DomainCreator.getSalesforceSitesHostname().toLowerCase());
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'GuestShield AI: could not read site hostnames: ' + e.getMessage());
        }
        return hosts;
    }

    /** Turns a live-test result into findings for the scan record. */
    public static List<GuestModels.Finding> toFindings(Result r, GuestRules.Settings s) {
        List<GuestModels.Finding> out = new List<GuestModels.Finding>();
        if (!r.ran) {
            return out;
        }
        if (!r.publicApiOpen) {
            out.add(new GuestModels.Finding('Pass', 'GS08', r.siteName, 'Anonymous GraphQL requests are blocked', r.message, 'No action needed.', null));
            return out;
        }
        List<String> leaking = new List<String>();
        Boolean sensitiveLeak = false;
        for (ObjectResult o : r.objects) {
            if (o.readable) {
                leaking.add(o.objectName + ' (' + o.count + ')');
                sensitiveLeak = sensitiveLeak || GuestRules.isSensitive(o.objectName, s);
            }
        }
        String fix = 'Experience Builder → Workspaces → Administration → Preferences → uncheck "Allow guest users to access public APIs". Then remove guest Read access on the objects listed.';
        if (leaking.isEmpty()) {
            out.add(new GuestModels.Finding('Medium', 'GS08', r.siteName, 'Public APIs are open to anonymous visitors',
                'The site answers anonymous GraphQL requests, but none of the tested objects returned records. Any future guest permission mistake would be exposed immediately.', fix, null));
        } else {
            out.add(new GuestModels.Finding(sensitiveLeak ? 'Critical' : 'High', 'GS08', r.siteName, 'Anonymous GraphQL returns records',
                'An anonymous request returned record counts for: ' + String.join(leaking, ', ') + '. Attackers can page through these records.', fix, null));
        }
        return out;
    }
}
