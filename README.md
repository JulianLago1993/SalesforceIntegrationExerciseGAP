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
3. Send `1 - valid event (200)` : expected response is `200`.
4. Send `2 - invalid signature (401)` : expected response is `401`.
5. Send `3 - empty body (400)`: expected response is `400`.

Signed requests calculate `Orders-Signature` in a pre-request script,
using the fixture secret from the spec.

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