/**
 * Weekly GuestShield AI scan. Sends a Salesforce notification to the user who scheduled it
 * when critical findings appear.
 *
 * Schedule:  GuestScanJob.scheduleWeekly();
 */
public with sharing class GuestScanJob implements Schedulable {
    public static final String JOB_NAME = 'GuestShield AI weekly scan';

    @TestVisible
    private static Integer notificationsSent = 0;

    public static Id scheduleWeekly() {
        return System.schedule(JOB_NAME, '0 0 6 ? * MON', new GuestScanJob());
    }

    public void execute(SchedulableContext context) {
        GuestScanner.ScanResult r = GuestScanner.run('Scheduled');
        if (r.critical > 0) {
            notify(r);
        }
    }

    @TestVisible
    private static void notify(GuestScanner.ScanResult r) {
        List<CustomNotificationType> types = [SELECT Id FROM CustomNotificationType WHERE DeveloperName = 'GuestShield_Alert' LIMIT 1];
        if (types.isEmpty() || r.scanId == null) {
            return;
        }
        Messaging.CustomNotification n = new Messaging.CustomNotification();
        n.setNotificationTypeId(types[0].Id);
        n.setTitle('GuestShield AI: ' + r.critical + ' critical guest exposure finding' + (r.critical == 1 ? '' : 's'));
        n.setBody(r.summary.abbreviate(750));
        n.setTargetId(r.scanId);
        try {
            n.send(new Set<String>{ UserInfo.getUserId() });
            notificationsSent++;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'GuestShield AI: could not send alert: ' + e.getMessage());
        }
    }
}
