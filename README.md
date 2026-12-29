# Order Status Integration

## Overview
This is a simulated integration exercise. It keeps Salesforce accounts
and orders up to date based on events from an external system.

Orders is the external system of record for accounts and orders. 
This integration keeps a read-only copy in Salesforce, so a CX user can open
an Account and see its orders and their current status.

- Orders sends a signed status event to an Apex REST endpoint.
- Salesforce verifies the signature, ignores duplicates and saves the
  new status.
  - Statuses, in order: `created`, `inProgress`, `waitingForParticipant`, `sent`, `cleared`, `returned`.
  - `returned` can follow `sent` or `cleared`.
  - A status never moves backward.
- An asynchronous job calls the Orders API for the details the event
  doesn't include, such as the amount and account name.

Orders is mocked for this exercise: events are simulated with Postman,
and API responses with a mock service.

## Design and tradeoffs

Orders (External System) sends an event → Salesforce verifies it and saves the status → an async job fetches the order (and the account, if new)

**Public Site endpoint.** 
The sender provides a signature, not an OAuth token. Tradeoff: the URL is public, so nothing is processed before verification.

**Status saved before any callout.** 
It stays current even if the Orders API is down. Tradeoff: details may briefly be missing.

**A summary is persisted.** 
Users can list and report on orders without callouts. Tradeoff: copied data can go stale.

**Custom Order__c.** 
Avoids standard Order's activation rules. Tradeoff: no standard Order features.

**Event log with a unique event ID.** 
Handles redelivery and helps troubleshooting. Tradeoff: it grows and needs purging.

### Event processing
Each event goes through these checks in order:

1. Invalid signature: return 401 and do nothing else.
2. Malformed body or missing fields: return 400.
3. Event ID already processed: return 200 and do nothing.
4. Status would move backward: log it, return 200 and leave the order
   unchanged.
5. Otherwise: save the new status, queue the callout and return 200.

Unexpected failures return 500, so Orders retries the event.

## What is persisted, and why


## Setup and deployment
Create an `Orders Config` custom metadata record named `Default`, and
set `Shared Secret` to the value from the spec.

### Deploy
```bash
sf project deploy start --source-dir force-app
```

### Assign permissions
```bash
sf org assign permset --name Orders_CX_User --name Orders_Admin
```
- `Orders_CX_User`: read-only access to accounts and orders.
- `Orders_Admin`: access to the event log for troubleshooting.

### Post-deploy: public Site
1. In Setup, open **Sites** and register your Site domain if asked.
2. Create a Site labeled `Orders Webhook` and activate it.
3. In **Public Access Settings → Apex Class Access**, add
   `OrdersEventsResource`.

Endpoint: `https://<your-site-domain>/services/apexrest/orders/events`

## Simulating events
1. Import the collection from the `postman/` folder into Postman.
2. Set the `baseUrl` collection variable to your Site URL.
3. Run the folders below in order, one request at a time.

Every request is signed by a pre-request script, using the fixture secret
from the spec.

### Sample Sequence
In Postman: Order A is `ord_77d1e9` and order B is `ord_52ab10`.
The five events from the spec. Each returns `200`. Afterwards,
`ord_77d1e9` is `sent`, `ord_52ab10` is `cleared`, and the redelivered
`evt_001` has been processed only once.

### Test Cases
| Request | What it checks | Expected |
|---|---|---|
| `1 - valid event (200)` | A signed event is accepted. After the sample sequence it is a duplicate, so nothing changes. | `200` |
| `2 - invalid signature (401)` | A wrong signature is rejected. | `401` |
| `3 - empty body (400)` | A signed but invalid body is rejected. | `400` |
| `4 - late event (200)` | An earlier status can't move a `sent` order backward. Logged as `Ignored`. | `200` |


### Resetting test data
Processed events are skipped if sent again. To replay the sequence from
a clean state, run:

```bash
sf apex run --file scripts/apex/resetRecords.apex
```

This deletes all `Order_Event__c` and `Order__c` records, and the Accounts
created from Orders (those with an `Orders_Id__c`). Use it only in a
development org.

## Questions I would have asked

- **Do incoming orders need to follow Salesforce's standard Order lifecycle, with its validations?**
  Assumption: no. Orders owns the lifecycle and validates its own data, and users only view it in Salesforce. That's why I used a custom Order__c object.

## Deliberately left out
## AI usage