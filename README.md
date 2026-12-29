# Order Status Integration

## Overview
A simulated integration exercise. Orders is the external system of record
for accounts and orders. Salesforce keeps a read-only copy, so a CX user
can open an Account and see its orders and their current status.

1. Orders sends a signed status event to an Apex REST endpoint.
2. Salesforce verifies the signature, ignores duplicates and saves the status.
3. An asynchronous job calls the Orders API for details the event doesn't
   include: the order amount and the account name.

Orders is mocked: events are sent with Postman, and API responses come from
a Postman mock server.

**Statuses, in order:** `created` → `inProgress` → `waitingForParticipant` →
`sent` → `cleared` → `returned`. An event is applied only if its status is
later than the current one.

## Design and tradeoffs

- **Public Site endpoint**
  - Why: the sender provides a signature, not an OAuth token.
  - Tradeoff: the URL is public, so every request is verified before anything is processed.
- **Status saved before any callout**
  - Why: it stays current even if the Orders API is down.
  - Tradeoff: details may briefly be missing.
- **Events own the status, callouts add details**
  - Why: status changes come from a single source.
  - Tradeoff: a missed event leaves the status stale until the next one.
- **Details fetched in a Queueable**
  - Why: Orders gets a fast response. Rate limits and server errors are retried (up to 3 attempts).
  - Tradeoff: other failures, and exhausted retries, only reach debug logs.
- **A summary is persisted**
  - Why: users can list and report on orders without callouts.
  - Tradeoff: copied data can go stale.
- **Custom `Order__c` object**
  - Why: it avoids standard Order's activation rules.
  - Tradeoff: no standard Order features.
- **Event log with a unique event ID**
  - Why: it handles redelivery and helps troubleshooting.
  - Tradeoff: it grows and needs purging.
- **Guest writes use `without sharing` and system mode**
  - Why: the guest user needs no direct access to the records.
  - Tradeoff: the code must enforce the checks itself.

### Code structure

- `OrdersEventsResource`: HTTP handling
- `OrdersSignatureVerifier`: signature verification
- `OrdersEventPayload`: parsing and validation
- `OrdersEventService`: business rules
- `OrdersSyncJob`: asynchronous enrichment
- `OrdersApiClient`: callouts

### Event processing
Each event goes through these checks in order:

1. Invalid signature: return `401`.
2. Malformed body or missing values: return `400`.
3. Event ID already processed: return `200` and do nothing.
4. Status not later than the current one: log as `Ignored`, return `200`.
5. Otherwise: save the status, queue the callout and return `200`.

Unexpected failures return `500` and roll back, so Orders can retry.

## What is persisted, and why

- **Account**
  - Fields: Orders ID, name, last synced time
  - Why: to match events to accounts, and so CX can search by name
- **`Order__c`**
  - Fields: Orders ID, order number, account, status, amount, status time
  - Why: what CX needs to track an order
- **`Order_Event__c`**
  - Fields: event ID, type, time, result, order
  - Why: deduplication and troubleshooting

Not stored: participant reference, order creation date, currency (USD
assumed) and order lines.

## Setup and deployment

**Prerequisites:** a Developer Edition org, Salesforce CLI (authorized to the
org), Git and Postman.

### 1. Deploy the code
Creates the objects, classes, permission sets and the Account layout.

```bash
sf project deploy start --source-dir force-app
sf org assign permset --name Orders_CX_User --name Orders_Admin
```

- `Orders_CX_User`: read-only access to accounts and orders.
- `Orders_Admin`: read access to the event log.

The deploy replaces `Account Layout` to add the custom Orders related list.
If your Account page uses another layout, add the list manually.

### 2. Store the shared secret
Used to verify event signatures. In Setup, open **Custom Metadata Types →
Orders Config → Manage Records**, create a record named `Default` and set
**Shared Secret** to the value from the spec.

### 3. Create the mock Orders API
Answers the callouts. In Postman, import the `Orders API Mock` collection from
`postman/`, create a public mock server from it and copy its URL.

### 4. Configure the callout credentials
Keeps the URL and token out of the code.

1. Create an **External Credential** `Orders_API` with the **Custom** protocol.
2. Add a principal named `Orders`.
3. Add a custom header `Authorization` with value `Bearer mock-token`.
4. Create a **Named Credential** `Orders_API` with URL `<your-mock-url>/v1`,
   linked to that External Credential. Leave **Generate Authorization Header**
   unchecked.

### 5. Create the public Site
Lets Orders call Salesforce without logging in.

1. In Setup, open **Sites** and register your Site domain if asked.
2. Create a Site labeled `Orders Webhook` and activate it.
3. In **Public Access Settings → Apex Class Access**, add
   `OrdersEventsResource`.

### 6. Let the Site guest user make callouts

1. Create a permission set `Orders Guest Callout` with no license.
2. Under **External Credential Principal Access**, enable `Orders_API - Orders`.
3. Under **Object Settings → User External Credentials**, enable **Read**.
4. Assign it to the Site guest user.

Endpoint: `https://<your-site-domain>/services/apexrest/orders/events`

## Testing

Import the `Orders Events` collection from `postman/` and set its `baseUrl`
variable to your Site URL. A pre-request script signs each request with the
fixture secret from the spec.

Run the folders in order, one request at a time.

### Sample Sequence
The five events from the spec, for order A (`ord_77d1e9`) and order B
(`ord_52ab10`). Each returns `200`. Afterwards A is `sent`, B is `cleared`,
and the redelivered `evt_001` has been processed once.

### Test Cases

- `1 - valid event (200)`: a signed event is accepted. Here it is a duplicate,
  so nothing changes. Returns `200`.
- `2 - invalid signature (401)`: a wrong signature is rejected. Returns `401`.
- `3 - empty body (400)`: a signed but invalid body is rejected. Returns `400`.
- `4 - late event (200)`: an earlier status can't move a `sent` order backward.
  It is logged as `Ignored`. Returns `200`.

Open the `Northwind Plan Sponsor LLC` account to see both orders.

### Reset test data
Processed events are skipped if sent again. To start over:

```bash
sf apex run --file scripts/apex/resetRecords.apex
```

This deletes all `Order__c` and `Order_Event__c` records and the Accounts
created from Orders. Use it only in a test org for this exercise.

## Questions I would have asked

**Do incoming orders need to follow Salesforce's standard Order lifecycle and
validations?**
Assumption: no. Orders owns the lifecycle and users only view orders in
Salesforce, so I used a custom object.

**What event volume should we expect at peak?**
Assumption: low enough to stay within 60 API requests per minute.

**Can events missed while the subscription is suspended be replayed?**
Assumption: yes, Orders can redeliver them once the subscription is restored,
and duplicates are safe to resend.

**Can an amount change without a status change?**
Assumption: no. I expect every change that matters to come with a status
change, since that is what refreshes the amount.

**Does CX need order line details?**
Assumption: no. The status and amount answer the main CX question.

## Deliberately left out

- **Order lines.** Skipped to fit the time limit. They could be stored or read
  live later.
- **Lightning Web Component.** A standard related list meets the requirement,
  with less code to maintain.
- **Apex tests.** Not scored for this exercise; I tested with Postman. I'd add
  them before any real deployment.
- **Recovery of missed events.** A scheduled job could re-read orders for
  known accounts.
- **Failure monitoring.** A real setup would record callout errors and alert
  someone.
- **Throttling across jobs.** Each event starts its own job, so high volume
  would need batching to respect the rate limit.

## AI usage

I used Claude in chat to discuss the overall design of the integration and to
decide on tradeoffs and design patterns. It wrote the general structure of the
code, which I reviewed and edited where necessary. It also helped with the
Postman tests, this README, and fixing small configuration errors around the
Named Credential and guest user permissions.