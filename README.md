# GuestShield AI: Guest User & GraphQL Exposure Scanner for Salesforce

[![Validate](https://github.com/pavankoppula25/salesforce-experience-shield/actions/workflows/validate.yml/badge.svg)](https://github.com/pavankoppula25/salesforce-experience-shield/actions/workflows/validate.yml)
![Apex](https://img.shields.io/badge/Apex-API%2062.0-00A1E0)
![LWC](https://img.shields.io/badge/LWC-Lightning%20Web%20Components-032D60)
![License](https://img.shields.io/badge/license-MIT-green)

**[Try the interactive demo →](https://pavankoppula25.github.io/salesforce-experience-shield/docs/demo/)**

Attackers are mass-scanning public Salesforce Experience Cloud sites and pulling CRM data through **guest users with too much access**. They use the Aura endpoint and, on newer Lightning Web Runtime (LWR) sites, the **GraphQL** endpoint at `/webruntime/api/services/data/vXX.0/graphql`. Salesforce has confirmed this is a configuration problem, not a platform flaw. Every org with a public site needs to check what its guest users can reach.

GuestShield AI runs **inside your org**, built entirely in Apex and Lightning Web Components. It:

1. **Scans every active public site:** the guest profile, the permission sets assigned to the guest user, object and field access, external sharing defaults, guest API switches and self-registration.
2. **Runs a live test.** It sends the same anonymous GraphQL request attackers send to your own LWR site, asking for record **counts only**, and shows exactly what an anonymous visitor sees.
3. **Scores the org from 0 to 100,** lists every finding by severity with the exact Setup steps to fix it, and keeps a history so you can show the fixes worked.
4. **Scans weekly** and alerts you about critical findings, and answers **"Is our public site leaking data?"** through an Agentforce action.

> GuestShield AI reads setup data only: sites, profiles and permissions. It never reads customer records. The live test asks for counts, not data, and refuses any domain that isn't one of your org's own sites.

## What it checks

| Check | Severity | Finding |
| --- | --- | --- |
| GS01 | 🔴 Critical | Guest user has **API Enabled**, from the profile or an assigned permission set. This is the access the attacks rely on |
| GS02 | 🟠 High, 🔴 with View All | Guest can **read a sensitive object** (Account, Contact, Case, User, Files, financial and insurance objects...) |
| GS03 | 🟠 High | Guest can **read sensitive fields**: SSN, birth date, account and routing numbers, card data, balances, medical fields |
| GS04 | 🟡 Medium | Guest can **create** sensitive records (normal web-form objects like Case and Lead are allowed) |
| GS05 | 🟡 Medium | **External sharing default** isn't Private on a guest-readable sensitive object |
| GS06 | 🟡 Medium | **Self-registration** is on, which turns a guest exposure into a logged-in account |
| GS07 | 🟡 Medium | Guest **Support API** or **Payments API** is on |
| GS08 | ✅ to 🔴 | **Live test:** does the site answer anonymous GraphQL requests, and what comes back? |
| GS09 | 🔵 Low | Guest can read a non-sensitive object, to confirm each one is needed |

Why the live test matters: on LWR sites, guest access to GraphQL is controlled by the Experience Builder preference **Allow guest users to access public APIs**, which Apex can't read. It's also easy to confuse with the guest profile's **API Enabled** permission and with the site's public-access setting. The live test removes the guesswork. A `401 INSUFFICIENT_ACCESS` means closed; a `200` means open.

## Quick start

```bash
git clone https://github.com/pavankoppula25/salesforce-experience-shield.git
cd salesforce-experience-shield
sf org login web --alias my-org
sf project deploy start --source-dir force-app --target-org my-org
sf org assign permset --name GuestShield_Admin --target-org my-org
sf org open --target-org my-org --path lightning/n/GuestShield_Console
```

Click **Run scan**. For the live test, add a Remote Site Setting for your site's domain first; see **[docs/SETUP.md](docs/SETUP.md)**.

## How to fix what it finds

1. **LWR sites:** Experience Builder → Workspaces → Administration → Preferences → uncheck **Allow guest users to access public APIs**.
2. **Guest profile:** System Permissions → uncheck **API Enabled**, and remove it from any permission set assigned to the guest user.
3. Remove guest **Read** on objects and fields the site doesn't need, and review guest sharing rules.
4. Set **Default External Access** to **Private** for sensitive objects.
5. Turn off **self-registration** if the site doesn't need it.
6. Test in a sandbox first, because some sites use guest API access for their forms.

## Project structure

```text
force-app/main/default/
├── classes/
│   ├── GuestOrgReader.cls         # reads sites, guest profiles, permission sets, object and field access
│   ├── GuestRules.cls             # turns what it read into findings with fixes; scoring
│   ├── GuestProbe.cls             # live anonymous GraphQL test (counts only, own domains only)
│   ├── GuestScanner.cls           # runs a scan and saves it
│   ├── GuestShieldController.cls  # Apex for the console
│   ├── GuestExposureAction.cls    # Agentforce: Check Guest Exposure
│   ├── GuestScanJob.cls           # weekly scan with critical alerts
│   └── *Test.cls                  # Apex tests (HTTP mocked)
├── lwc/guestShieldConsole/        # Scan, Live test and History tabs
├── objects/                       # Guest_Scan__c, Guest_Finding__c, GuestShield_Setting__mdt
└── permissionsets/                # GuestShield_Admin
```

## Related projects

- **[OrgShield AI](https://github.com/pavankoppula25/sf-orgshield-ai):** the command-line org security and AI risk scanner for CI pipelines.
- **[AgentShield AI](https://github.com/pavankoppula25/sf-agentshield-ai):** prompt-injection and data-leak protection for Agentforce agents.

## Limitations

- The live test covers LWR sites' GraphQL endpoint. Aura sites use `/s/sfsites/aura`; for those, the permission checks (especially GS01) are what matter.
- Guest **sharing rules** decide which records a guest can actually see. GuestShield AI flags the object and field access that makes exposure possible, and the live test shows what's actually reachable.
- The list of sensitive objects and the field-name pattern are configurable in **GuestShield Setting**, so add your own custom objects and fields.

## License

MIT. See [LICENSE](LICENSE).
