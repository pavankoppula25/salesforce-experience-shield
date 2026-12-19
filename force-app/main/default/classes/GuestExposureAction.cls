/**
 * Agentforce action for admins: "Is our public site leaking data to anonymous visitors?"
 */
public with sharing class GuestExposureAction {
    public class Response {
        @InvocableVariable(label='Score' description='0-100. Higher is safer.')
        public Integer score;
        @InvocableVariable(label='Critical Findings' description='Number of critical findings.')
        public Integer critical;
        @InvocableVariable(label='Summary' description='Plain-language summary with the most urgent fixes.')
        public String summary;
    }

    @InvocableMethod(
        label='Check Guest Exposure'
        description='Scans the org\'s public sites for data exposed to anonymous guest users (API access, readable objects and fields, self-registration) and returns a score and the most urgent fixes. For admins only.'
        category='GuestShield AI'
    )
    public static List<Response> check() {
        GuestScanner.ScanResult r = GuestScanner.run('Agent');
        Response res = new Response();
        res.score = r.score;
        res.critical = r.critical;
        List<String> lines = new List<String>{ r.summary };
        Integer shown = 0;
        for (GuestModels.Finding f : r.findings) {
            if (shown == 3 || (f.severity != 'Critical' && f.severity != 'High')) {
                break;
            }
            lines.add((shown + 1) + '. ' + f.severity + ': ' + f.title + ' (' + f.siteName + '). Fix: ' + f.fix);
            shown++;
        }
        res.summary = String.join(lines, '\n');
        return new List<Response>{ res };
    }
}
