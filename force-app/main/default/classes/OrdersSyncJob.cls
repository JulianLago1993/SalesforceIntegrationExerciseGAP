public without sharing class OrdersSyncJob
        implements Queueable, Database.AllowsCallouts {
    private static final Integer BATCH_SIZE = 40; // max 2 callouts each
    private static final Integer MAX_ATTEMPTS = 3;
    private List<String> orderIds;
    private Integer attempt;

    public OrdersSyncJob(List<String> orderIds, Integer attempt) {
        this.orderIds = orderIds;
        this.attempt = attempt;
    }

    public void execute(QueueableContext context) {
        List<String> pending = orderIds.clone();
        Set<String> batch = new Set<String>();
        while (!pending.isEmpty() && batch.size() < BATCH_SIZE) {
            batch.add(pending.remove(0));
        }

        List<Order__c> orderUpdates = new List<Order__c>();
        Map<Id, Account> accountUpdates = new Map<Id, Account>();
        List<String> retries = new List<String>();
        Integer delayMinutes = 0;

        for (Order__c o : [
            SELECT Orders_Id__c, Account__c, Account__r.Orders_Id__c,
                Account__r.Orders_Synced_At__c
            FROM Order__c
            WHERE Orders_Id__c IN :batch WITH SYSTEM_MODE
        ]) {
            try {
                Map<String, Object> data =
                    OrdersApiClient.getOrder(o.Orders_Id__c);
                Map<String, Object> amount =
                    (Map<String, Object>) data.get('amount');
                orderUpdates.add(new Order__c(
                    Id = o.Id,
                    Amount__c = Decimal.valueOf((String) amount.get('value'))
                ));

                if (o.Account__c != null
                        && o.Account__r.Orders_Synced_At__c == null
                        && !accountUpdates.containsKey(o.Account__c)) {
                    Map<String, Object> account =
                        OrdersApiClient.getAccount(o.Account__r.Orders_Id__c);
                    accountUpdates.put(o.Account__c, new Account(
                        Id = o.Account__c,
                        Name = (String) account.get('name'),
                        Orders_Synced_At__c = System.now()
                    ));
                }
            } catch (OrdersApiClient.ApiException e) {
                if (e.statusCode == 429 || e.statusCode >= 500) {
                    retries.add(o.Orders_Id__c);
                    Integer seconds = e.retryAfter != null
                            && e.retryAfter.isNumeric()
                        ? Integer.valueOf(e.retryAfter) : 60;
                    delayMinutes = Math.min(10, (seconds + 59) / 60);
                } else {
                    System.debug(LoggingLevel.ERROR, e.getMessage());
                }
            } catch (CalloutException e) {
                retries.add(o.Orders_Id__c);
                delayMinutes = 1;
            }
        }

        Database.update(orderUpdates, AccessLevel.SYSTEM_MODE);
        Database.update(accountUpdates.values(), AccessLevel.SYSTEM_MODE);

        if (attempt < MAX_ATTEMPTS) {
            pending.addAll(retries);
        }
        if (!pending.isEmpty()) {
            System.enqueueJob(
                new OrdersSyncJob(
                    pending, retries.isEmpty() ? 1 : attempt + 1
                ),
                delayMinutes
            );
        }
    }
}