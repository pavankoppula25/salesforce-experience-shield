/**
 * Reads what anonymous visitors can reach through each active public site:
 * the guest user's profile and permission sets, object and field access, external sharing defaults,
 * guest API switches and Experience Cloud self-registration.
 *
 * Reads setup data only, never customer records. The running user needs View Setup and Configuration.
 */
public with sharing class GuestOrgReader {
    @TestVisible
    private static GuestModels.OrgSnapshot snapshotOverride;

    public static GuestModels.OrgSnapshot read(GuestRules.Settings settings) {
        if (snapshotOverride != null) {
            return snapshotOverride;
        }
        GuestModels.OrgSnapshot snap = new GuestModels.OrgSnapshot();
        List<Site> sites = [
            SELECT Id, Name, MasterLabel, SiteType, GuestUserId, OptionsAllowGuestSupportApi, OptionsAllowGuestPaymentsApi
            FROM Site
            WHERE Status = 'Active' AND GuestUserId != null
            ORDER BY MasterLabel
            LIMIT 200
        ];
        if (sites.isEmpty()) {
            snap.networks = networks(snap.warnings);
            return snap;
        }

        Set<Id> guestIds = new Set<Id>();
        Set<Id> siteIds = new Set<Id>();
        for (Site s : sites) {
            guestIds.add(s.GuestUserId);
            siteIds.add(s.Id);
        }
        Map<Id, User> guests = new Map<Id, User>([SELECT Id, Profile.Name FROM User WHERE Id IN :guestIds]);
        Map<Id, String> urls = baseUrls(siteIds, snap.warnings);

        // Every permission set the guest holds, including the one owned by its profile.
        Map<Id, List<PermissionSetAssignment>> byUser = new Map<Id, List<PermissionSetAssignment>>();
        Set<Id> psIds = new Set<Id>();
        for (PermissionSetAssignment psa : [
            SELECT AssigneeId, PermissionSetId, PermissionSet.Label, PermissionSet.IsOwnedByProfile, PermissionSet.PermissionsApiEnabled
            FROM PermissionSetAssignment
            WHERE AssigneeId IN :guestIds
        ]) {
            if (!byUser.containsKey(psa.AssigneeId)) {
                byUser.put(psa.AssigneeId, new List<PermissionSetAssignment>());
            }
            byUser.get(psa.AssigneeId).add(psa);
            psIds.add(psa.PermissionSetId);
        }

        Map<Id, List<ObjectPermissions>> objPerms = new Map<Id, List<ObjectPermissions>>();
        Set<String> objectNames = new Set<String>();
        for (ObjectPermissions op : [
            SELECT ParentId, SobjectType, PermissionsRead, PermissionsCreate, PermissionsEdit, PermissionsViewAllRecords
            FROM ObjectPermissions
            WHERE ParentId IN :psIds AND (PermissionsRead = true OR PermissionsCreate = true)
            LIMIT 5000
        ]) {
            if (!objPerms.containsKey(op.ParentId)) {
                objPerms.put(op.ParentId, new List<ObjectPermissions>());
            }
            objPerms.get(op.ParentId).add(op);
            objectNames.add(op.SobjectType);
        }

        Pattern sensitive = settings.fieldPattern;
        Map<Id, Set<String>> fieldsByPs = new Map<Id, Set<String>>();
        for (FieldPermissions fp : [
            SELECT ParentId, Field
            FROM FieldPermissions
            WHERE ParentId IN :psIds AND PermissionsRead = true
            LIMIT 10000
        ]) {
            String fieldName = fp.Field.substringAfter('.');
            if (sensitive != null && sensitive.matcher(fieldName).find()) {
                if (!fieldsByPs.containsKey(fp.ParentId)) {
                    fieldsByPs.put(fp.ParentId, new Set<String>());
                }
                fieldsByPs.get(fp.ParentId).add(fp.Field);
            }
        }

        Map<String, String> externalSharing = externalSharing(objectNames, snap.warnings);

        for (Site s : sites) {
            GuestModels.SiteInfo info = new GuestModels.SiteInfo();
            info.siteId = s.Id;
            info.name = s.Name;
            info.label = s.MasterLabel;
            info.siteType = s.SiteType;
            info.baseUrl = urls.get(s.Id);
            info.guestUserId = s.GuestUserId;
            info.guestProfileName = guests.containsKey(s.GuestUserId) ? guests.get(s.GuestUserId).Profile.Name : null;
            info.supportApi = s.OptionsAllowGuestSupportApi == true;
            info.paymentsApi = s.OptionsAllowGuestPaymentsApi == true;

            Map<String, GuestModels.ObjectAccess> access = new Map<String, GuestModels.ObjectAccess>();
            Set<String> fields = new Set<String>();
            List<PermissionSetAssignment> assignments = byUser.containsKey(s.GuestUserId)
                ? byUser.get(s.GuestUserId)
                : new List<PermissionSetAssignment>();
            for (PermissionSetAssignment psa : assignments) {
                String source = psa.PermissionSet.IsOwnedByProfile ? 'guest profile' : 'permission set ' + psa.PermissionSet.Label;
                if (psa.PermissionSet.PermissionsApiEnabled == true) {
                    info.apiEnabled = true;
                    info.apiEnabledBy = info.apiEnabledBy == null ? source : info.apiEnabledBy + ', ' + source;
                }
                if (objPerms.containsKey(psa.PermissionSetId)) {
                    for (ObjectPermissions op : objPerms.get(psa.PermissionSetId)) {
                        GuestModels.ObjectAccess oa = access.containsKey(op.SobjectType) ? access.get(op.SobjectType) : new GuestModels.ObjectAccess();
                        oa.objectName = op.SobjectType;
                        oa.canRead = oa.canRead || op.PermissionsRead;
                        oa.canCreate = oa.canCreate || op.PermissionsCreate;
                        oa.canEdit = oa.canEdit || op.PermissionsEdit;
                        oa.viewAll = oa.viewAll || op.PermissionsViewAllRecords;
                        oa.grantedBy = oa.grantedBy == null ? source : (oa.grantedBy.contains(source) ? oa.grantedBy : oa.grantedBy + ', ' + source);
                        oa.externalSharing = externalSharing.get(op.SobjectType);
                        access.put(op.SobjectType, oa);
                    }
                }
                if (fieldsByPs.containsKey(psa.PermissionSetId)) {
                    fields.addAll(fieldsByPs.get(psa.PermissionSetId));
                }
            }
            info.objects = access.values();
            info.sensitiveFields = new List<String>(fields);
            info.sensitiveFields.sort();
            snap.sites.add(info);
        }
        snap.networks = networks(snap.warnings);
        return snap;
    }

    private static Map<Id, String> baseUrls(Set<Id> siteIds, List<String> warnings) {
        Map<Id, String> urls = new Map<Id, String>();
        try {
            // Dynamic so the class deploys even where DomainSite fields differ; failures become a warning.
            for (SObject ds : Database.query('SELECT SiteId, PathPrefix, Domain.Domain FROM DomainSite WHERE SiteId IN :siteIds')) {
                Id siteId = (Id) ds.get('SiteId');
                SObject domain = ds.getSObject('Domain');
                if (!urls.containsKey(siteId) && domain != null) {
                    String prefix = (String) ds.get('PathPrefix');
                    urls.put(siteId, 'https://' + (String) domain.get('Domain') + (String.isBlank(prefix) ? '' : prefix));
                }
            }
        } catch (Exception e) {
            warnings.add('Could not read site domains, so enter each site URL for the live test. (' + e.getMessage() + ')');
        }
        return urls;
    }

    private static Map<String, String> externalSharing(Set<String> objectNames, List<String> warnings) {
        Map<String, String> models = new Map<String, String>();
        if (objectNames.isEmpty()) {
            return models;
        }
        try {
            for (SObject ed : Database.query(
                'SELECT QualifiedApiName, ExternalSharingModel FROM EntityDefinition WHERE QualifiedApiName IN :objectNames'
            )) {
                models.put((String) ed.get('QualifiedApiName'), String.valueOf(ed.get('ExternalSharingModel')));
            }
        } catch (Exception e) {
            warnings.add('Could not read external sharing defaults. (' + e.getMessage() + ')');
        }
        return models;
    }

    /** Experience Cloud sites with self-registration turned on. Uses describe so orgs without Experience Cloud still compile and run. */
    private static List<GuestModels.NetworkInfo> networks(List<String> warnings) {
        List<GuestModels.NetworkInfo> result = new List<GuestModels.NetworkInfo>();
        Schema.SObjectType networkType = Schema.getGlobalDescribe().get('Network');
        if (networkType == null) {
            return result;
        }
        if (!networkType.getDescribe().fields.getMap().containsKey('optionsselfregistrationenabled')) {
            return result;
        }
        try {
            for (SObject n : Database.query('SELECT Name, OptionsSelfRegistrationEnabled FROM Network WHERE Status = \'Live\' LIMIT 200')) {
                GuestModels.NetworkInfo info = new GuestModels.NetworkInfo();
                info.name = (String) n.get('Name');
                info.selfRegistration = n.get('OptionsSelfRegistrationEnabled') == true;
                result.add(info);
            }
        } catch (Exception e) {
            warnings.add('Could not read self-registration settings. (' + e.getMessage() + ')');
        }
        return result;
    }
}
