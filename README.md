# DownWork

DownWork is a local freelance marketplace for the existing **FreelanceMarketplace** SQL Server database. One FastAPI process serves both the React application and the API at http://localhost:5000. All listings, identities, balances, fees and work records come from SQL Server. Payments are simulated in USD.

## Run on this computer

If the server is already running, open http://localhost:5000. Otherwise use PowerShell.

```powershell
Set-Location 'D:\Database Systems Project\DownWork'
.\.venv\Scripts\python.exe backend\main.py
```

Keep the terminal open. Ctrl+C stops the server. The local database already has the authentication extension. Keep the existing database and skip restoration here.

## Features

- Browse jobs, talent and services, search and filter, sort and paginate, inspect profiles, packages, FAQs and reviews.
- Register as a client or freelancer. Update profile details, company information, work samples, education, experience, certificates, skills, categories and languages.
- Clients post jobs, shortlist and invite talent, negotiate proposals, review work and manage contracts. Freelancers save searches and jobs, bid, send counteroffers, manage packages and respond to custom requests.
- Fund fixed-price milestones or hourly weeks, submit deliveries and timesheets, request revisions, approve work, manage changes and submit reviews and replies.
- Use conversations, link attachments, meetings, notifications, preferences, announcements, blocking, warnings and verification.
- Track simulated deposits, withdrawals, wallet entries, escrow, invoices, refunds, dispute evidence and rulings.
- Administrators see statistics and permission-specific controls for members, reports, moderation, verification, directories, templates, configuration, fee schedules, admin roles and audit history.

## Files and technologies

| Path | Purpose |
| --- | --- |
| backend/main.py | FastAPI, signed sessions, PyODBC connection and server-side catalog of queries, role checks and actions |
| backend/export_sql.py | Generate the SQL Server workbook from that catalog |
| backend/test_workflows.py | Rollback-only HTTP integration test |
| frontend/app.jsx and style.css | React, Lucide, Manrope and responsive styles |
| frontend/dist/ | Prebuilt production bundle, HTML, local font and original illustration. Keep the whole directory |
| frontend/smoke.cjs | Optional Chrome navigation checks |
| database/03_Backend_Queries.sql | Standalone numbered SSMS query examples |
| database/04_Authentication.sql | Re-runnable additive credential table migration |
| database/FreelanceMarketplace.bak | Local copy-only backup, excluded from Git. Transfer separately with the source on trusted media |
| .env.example | Windows integrated connection defaults |
| requirements.txt and requirements-test.txt | Runtime and optional test dependencies |

The original 01 and 02 creation and seed scripts are external to the application. DownWork never runs them. Restoring the backup supplies the original schema and data.

## Set up another Windows computer

1. Install 64-bit Python with the Windows launcher, SQL Server Database Engine, SSMS, and Microsoft ODBC Driver 18 for SQL Server (x64). This project was tested with Python 3.14 and SQL Server 2025. Use SQL Server 2025 or a compatible later engine for the supplied version 17 native backup. Older SQL Server engines cannot restore it. Node.js and npm are optional development tools.
2. Copy the repository and the separate backup. Do not transfer the virtual environment. If a suitable FreelanceMarketplace database already exists, skip restoration.
3. In SSMS connect to the target instance with Windows Authentication. Copy the backup to a directory the SQL Server service account can read, such as the instance Backup folder. Right-click **Databases → Restore Database**. Choose **Device**, add the backup, select the full backup set, and set the destination to **FreelanceMarketplace**. On **Files** relocate both files into the target instance data and log directories. Check that no existing files or database will be overwritten. Leave overwrite disabled. Restore with recovery and refresh Databases.
4. Open a query window on the restored database. Check the target and run the contents of database/04_Authentication.sql in that database. This creates dbo.DownWorkCredential only if missing. The supplied backup already includes the empty extension. Migration requires permission to create the table and its foreign key. Runtime uses the Windows identity running Python and needs read and write access to the marketplace tables.
5. In PowerShell, in the folder containing README.md, create an environment and install dependencies. The commands use the virtual environment directly so no execution policy changes are needed.

```powershell
py -3.14 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
if (!(Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

6. Save the configuration and start DownWork.

```powershell
.\.venv\Scripts\python.exe backend\main.py
```

7. Open http://localhost:5000. Check http://localhost:5000/api/session for the current live counts. The interactive API reference is at http://localhost:5000/docs.

## Local configuration and demo access

| Variable | Meaning |
| --- | --- |
| DB_SERVER | Defaults to localhost. For a named instance use e.g. localhost\SQLEXPRESS |
| DB_NAME | FreelanceMarketplace |
| DB_DRIVER | Exact installed driver display name, normally ODBC Driver 18 for SQL Server |
| DB_TRUST_CERT | yes for a local self-signed SQL Server. The connection uses encryption and Windows authentication |
| SESSION_SECRET | Blank creates a random signing secret each time the server starts. Set a private random value to retain sessions after restart |
| DEMO_MODE | 0 by default in the example. Set to 1 only for a trusted local demonstration and restart |

Keep .env private. Process environment variables take precedence over .env. To generate a secret run ` .\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_hex(32))" ` and paste the result into SESSION_SECRET.

This workstation's local .env enables demo mode. Choose **Log in** and select a demo identity.

| Account | Role |
| --- | --- |
| Mariam Mansour | Client |
| Dina Khalil | Freelancer |
| Dina Adel | Administrator with Operations permissions |

The demo buttons grant passwordless access to these specific seeded accounts including real administrative writes. Use only on a trusted local machine. Changes persist. Disable demo mode after demonstrating, sign out and restart with a fresh secret. The app binds to loopback. Keep it off public networks. Sign up to test your own credentials. Passwords use per-user random salts and PBKDF2-HMAC-SHA256. Registration cannot claim existing addresses or create administrator accounts. Seeded accounts have no default passwords.

## Guided walkthrough

- Use separate browser profiles for the client and freelancer so their sessions stay independent. Navigate using Dashboard, the workspace sidebar or the mobile page selector. Select a card or Details for child records and related pages. Search runs across records visible to your account. Refresh to see another user's updates.
- As a client, use Wallet → Deposit, then My postings → Post a job. Open the posting to add skills or links. Select Talent → a profile → Invite. Create a list in Lists before shortlisting.
- As a freelancer, open Jobs, select that listing and Apply. As the client open Proposals → Negotiate and then Offers → Make offer. The other party can counter or accept the latest version. Review the resulting agreement in Contracts.
- For fixed work, fund the initial stage in Milestones. The freelancer submits there. The client uses Deliveries to request revisions or release payment. For hourly work, fund a week from Contracts, then log hours in Weeks. Approve the timesheet in Timesheets. The system returns unused prepaid hours and their corresponding client fee. Complete the contract when outstanding work is settled.
- For direct purchases, use My services → Create service, then Add package. Clients select Services → a service → Packages → Order package. The seller submits in Orders and the client approves in Deliveries. Reviews become available after completion.
- Funding debits the client for principal plus the current client fee. The seller receives released funds less commission. Open disputes on held funds freeze ordinary release. Operations can resolve in Disputes using a client refund percentage. Simulated withdrawals require a demo method. Enter labels only and never supply payment credentials.
- Meetings store a schedule in server-local time. Attachments reference HTTP(S) URLs. Original seed paths such as /demo/... are metadata, and their binary files were not present. In-app notifications use Web preferences. The project does not send external mail, host video calls, upload files or connect to real payment gateways.

## HTTP API

The frontend and API use the same origin. Send JSON and keep the signed HTTP-only session cookie. Use the paths below with URL-encoded page and action names.

| Method and path | Purpose |
| --- | --- |
| GET /api/session | Current user, allowed pages, permissions, counts, options, numeric fields and enabled demos |
| POST /api/auth/register | name, city, country, email, password (8+ characters), role. Client requires industry. Freelancer requires headline and rate |
| POST /api/auth/login | email and password |
| POST /api/auth/demo | user_id from the demo array, local demo mode only |
| POST /api/auth/logout | Send an empty JSON object |
| GET /api/page/{page} | Page actions plus items containing data, a record key and permitted actions |
| GET /api/detail/{page}/{key} | Authorized linked records, such as conversation history or evidence |
| POST /api/action/{page}/{label} | Send field names and values from the permitted action. Include key for row actions. Optional field names end in ? in metadata. Strip that suffix from the submitted name |
| GET /openapi.json | Machine-readable endpoint definitions |

For example, after logging in as a freelancer, retrieve `GET /api/page/Jobs` and select an item advertising Save job. POST to `/api/action/Jobs/Save%20job` with `{"key":"<current item key>"}`. Retrieve Saved jobs to confirm. Do not hardcode keys. Each action rechecks role, ownership, current state and key in a serializable transaction. Successful writes commit together. Exceptions roll back. Errors use a detail field with HTTP 401, 403, 409 or 422 as applicable.

## SQL deliverable and testing

Open database/03_Backend_Queries.sql in a new SSMS session. Run the initial USE and SET batch and then a numbered batch. The file contains 248 statements or multi-statement batches including expanded variants of dynamically generated actions. Adjust declared values to matching record IDs and states. Runtime SQL uses bound parameters. Examples wrap writes in transactions with rollback. Constraints may reject an example if its input does not match the restored data. SQL Server can consume identity numbers even on rollback. Run demonstrations on a disposable restored copy with no other open transaction.

```powershell
.\.venv\Scripts\python.exe backend\export_sql.py
.\.venv\Scripts\python.exe -m pip install -r requirements-test.txt
.\.venv\Scripts\python.exe backend\test_workflows.py
```

The integration test assumes the original demo identities, permissions, categories, skills and fee rates. Run it in isolation against a test restore. It temporarily performs administrative actions and exercises all 148 action definitions. It shares one connection and rolls back at the end, so it can lock records during execution. It does not reset identity sequences.

To rebuild the frontend after source changes, install Node.js with npm and use the following commands. The HTML and SVG live directly in dist. The build replaces only the generated bundle and font.

```powershell
Set-Location frontend
npm ci
npm run build
```

For the optional browser test, install Google Chrome, run the local server with demo mode enabled, then execute `npm install --no-save --package-lock=false playwright` and `node smoke.cjs` from frontend. It checks search, pagination, mobile filters, demo navigation and selected record dialogs.

## Troubleshooting

- **Python opens the Microsoft Store** — use py -0p to list installations and the explicit virtual environment path above.
- **ODBC IM002** — run `Get-OdbcDriver -Name '*SQL Server*'` and match DB_DRIVER and the Python architecture.
- **Login failed or database unavailable** — check the SQL Server service, instance name and Windows login permissions. Connect from SSMS under that same identity. The backend never requires a SQL password.
- **Missing DownWorkCredential** — select the correct database and run migration 04. Do not run any seed or drop scripts.
- **Restore fails** — check the engine version, service account folder access and destination data and log paths. Keep the source backup unchanged.
- **Port 5000 occupied** — check `Get-NetTCPConnection -LocalPort 5000`. Reuse an existing DownWork server or close the conflicting application before restarting.
- **Record changed or duplicate** — refresh and inspect the latest state. The schema prevents repeat applications, duplicate skills, duplicate reviews and deletion of records referenced by other tables.
- **No options in a form** — add the related record first, such as an open job, portfolio entry, payment method or talent list.
- **Slow pages** — the local edition retrieves role-scoped result sets and filters and paginates them in the browser. Large deployments would need server-side pagination, capacity planning and production authentication controls.
