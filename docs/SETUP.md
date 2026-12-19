# Setting up GuestShield AI

## 1. Deploy and assign access

```bash
sf project deploy start --source-dir force-app --target-org my-org
sf org assign permset --name GuestShield_Admin --target-org my-org
sf org open --target-org my-org --path lightning/n/GuestShield_Console
```

**GuestShield AI Admin** includes *View Setup and Configuration*, which the scanner needs to read sites, guest profiles and permissions. Give it to admins and security reviewers only.

## 2. Run a scan

Open the **GuestShield AI** tab and click **Run scan**. The scan reads setup data only, never customer records:

| Check | Severity | What it looks for |
| --- | --- | --- |
| GS01 | Critical | **API Enabled** on the guest profile or a permission set assigned to the guest user |
| GS02 | High (Critical with View All) | Guest **Read** on a sensitive object (Account, Contact, Case, User, Files and more) |
| GS03 | High | Guest **Read** on sensitive fields (SSN, birth date, account numbers, balances, card data...) |
| GS04 | Medium | Guest **Create** on sensitive objects other than normal web-form objects (Case, Lead) |
| GS05 | Medium | **External sharing default** not Private on a guest-readable sensitive object |
| GS06 | Medium | **Self-registration** on, which can turn a guest exposure into a logged-in account |
| GS07 | Medium | Guest **Support API** or **Payments API** on |
| GS08 | Pass to Critical | **Live test** result (step 3) |
| GS09 | Low | Guest Read on non-sensitive objects, to confirm each one is needed |

Edit which objects and fields count as sensitive in **Setup → Custom Metadata Types → GuestShield Setting → Default**.

## 3. Run the live test (LWR sites)

On Lightning Web Runtime (LWR) sites, guest access to GraphQL and the UI API is controlled by the Experience Builder preference **Allow guest users to access public APIs** (**Workspaces → Administration → Preferences**). Apex can't read that preference, so the live test checks it the way an attacker would.

1. **Setup → Remote Site Settings → New**, and enter the site's domain, for example `https://yourdomain.my.site.com`.
2. On the **Live test** tab, pick the site and check the URL. Include the site's path, for example `/support`, but not `/s`.
3. Click **Run live test**.

The test sends `POST /webruntime/api/services/data/vXX.0/graphql?asGuest=true` with no session, asking for `totalCount` on each sensitive object.
- **401 or 403** means the preference is off: **Pass**.
- **200** means the site answers anonymous GraphQL requests. Any object that returns a count is readable by anyone on the internet.

Safety:
- The test asks for counts only and never reads record data.
- It refuses any domain that isn't one of this org's own sites.

Aura sites use a different endpoint (`/s/sfsites/aura`). For those, rely on the permission checks in step 2. Turning off **API Enabled** on the guest profile is the key fix there.

## 4. Scan every week

Click **Scan weekly**, or run:

```bash
echo "GuestScanJob.scheduleWeekly();" | sf apex run --target-org my-org
```

The job runs every Monday at 6am. If it finds anything critical, it sends a Salesforce notification to the user who scheduled it.

## 5. Ask an agent

Add the **Check Guest Exposure** action (category **GuestShield AI**) to an internal Agentforce agent for admins. It runs a scan and returns the score and the three most urgent fixes. Don't add it to customer-facing agents.

## Fixing what it finds

1. In Experience Builder, uncheck **Allow guest users to access public APIs** (LWR sites).
2. On the guest profile, uncheck **API Enabled**, and remove it from any permission set assigned to the guest user.
3. Remove guest Read on objects and fields the site doesn't need, and review guest sharing rules.
4. Set **Default External Access** to Private for sensitive objects.
5. Turn off self-registration if the site doesn't need it.
6. Test every change in a sandbox first, because some sites rely on guest API access for their forms.
