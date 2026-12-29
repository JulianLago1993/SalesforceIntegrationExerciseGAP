public without sharing class OrdersEventService {
    // without sharing: called by the Site guest user, after the signature check
    private static final List<String> STATUS_ORDER = new List<String>{
        'created', 'inProgress', 'waitingForParticipant',
        'sent', 'cleared', 'returned'
    };

    public static void process(List<OrdersEventPayload> payloads) {
        Set<String> eventIds = new Set<String>();
        Set<String> orderIds = new Set<String>();
        Set<String> accountIds = new Set<String>();
        for (OrdersEventPayload p : payloads) {
            eventIds.add(p.eventId);
            orderIds.add(p.orderId);
            accountIds.add(p.accountId);
        }

        Set<String> seen = new Set<String>();
        for (Order_Event__c e : [
            SELECT Event_Id__c FROM Order_Event__c
            WHERE Event_Id__c IN :eventIds WITH SYSTEM_MODE
        ]) {
            seen.add(e.Event_Id__c);
        }

        Map<String, Account> accounts = new Map<String, Account>();
        for (Account a : [
            SELECT Orders_Id__c FROM Account
            WHERE Orders_Id__c IN :accountIds WITH SYSTEM_MODE
        ]) {
            accounts.put(a.Orders_Id__c, a);
        }

        List<Account> newAccounts = new List<Account>();
        for (OrdersEventPayload p : payloads) {
            if (!accounts.containsKey(p.accountId)) {
                // Placeholder name until the callout fetches the real one
                Account a = new Account(
                    Orders_Id__c = p.accountId,
                    Name = String.isBlank(p.accountNumber)
                        ? p.accountId : p.accountNumber
                );
                accounts.put(p.accountId, a);
                newAccounts.add(a);
            }
        }
        Database.insert(newAccounts, AccessLevel.SYSTEM_MODE);

        Map<String, Order__c> orders = new Map<String, Order__c>();
        for (Order__c o : [
            SELECT Orders_Id__c, Status__c FROM Order__c
            WHERE Orders_Id__c IN :orderIds WITH SYSTEM_MODE FOR UPDATE
        ]) {
            orders.put(o.Orders_Id__c, o);
        }

        Map<String, Order__c> changed = new Map<String, Order__c>();
        List<Order_Event__c> logs = new List<Order_Event__c>();
        List<String> logOrderIds = new List<String>();
        for (OrdersEventPayload p : payloads) {
            if (seen.contains(p.eventId)) {
                continue;
            }
            seen.add(p.eventId);

            Order__c o = orders.get(p.orderId);
            if (o == null) {
                o = new Order__c(
                    Orders_Id__c = p.orderId,
                    Name = String.isBlank(p.orderNumber)
                        ? p.orderId : p.orderNumber,
                    Account__c = accounts.get(p.accountId).Id
                );
                orders.put(p.orderId, o);
            }

            Boolean isNewer = STATUS_ORDER.indexOf(p.status)
                > STATUS_ORDER.indexOf(o.Status__c);
            if (isNewer) {
                o.Status__c = p.status;
                o.Source_Updated_At__c = p.occurredAt;
                changed.put(p.orderId, o);
            }

            logs.add(new Order_Event__c(
                Event_Id__c = p.eventId,
                Event_Type__c = 'order.' + p.status,
                Occurred_At__c = p.occurredAt,
                Result__c = isNewer ? 'Processed' : 'Ignored'
            ));
            logOrderIds.add(p.orderId);
        }

        Database.upsert(
            changed.values(), Order__c.Orders_Id__c, true,
            AccessLevel.SYSTEM_MODE
        );
        for (Integer i = 0; i < logs.size(); i++) {
            logs[i].Order__c = orders.get(logOrderIds[i]).Id;
        }
        Database.insert(logs, AccessLevel.SYSTEM_MODE);

        if (!changed.isEmpty()) {
    System.enqueueJob(
        new OrdersSyncJob(new List<String>(changed.keySet()), 1)
    );
}
    }
}