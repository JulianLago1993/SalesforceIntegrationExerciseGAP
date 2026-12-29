public inherited sharing class OrdersEventPayload {
    public class InvalidEventException extends Exception {}

    private static final Set<String> STATUSES = new Set<String>{
        'inProgress', 'waitingForParticipant', 'sent', 'cleared', 'returned'
    };

    public String eventId, status, orderId, orderNumber, accountId, accountNumber;
    public Datetime occurredAt;

    public static OrdersEventPayload parse(String body) {
        OrdersEventPayload result = new OrdersEventPayload();
        try {
            Map<String, Object> root = toMap(JSON.deserializeUntyped(body));
            Map<String, Object> event = toMap(root.get('event'));
            Map<String, Object> data = toMap(root.get('data'));

            result.eventId = (String) event.get('id');
            result.status = ((String) event.get('type')).removeStart('order.');
            result.occurredAt = (Datetime) JSON.deserialize(
                JSON.serialize(event.get('occurredAt')), Datetime.class
            );
            result.orderId = (String) data.get('orderId');
            result.orderNumber = (String) data.get('orderFriendlyId');
            result.accountId = (String) data.get('accountId');
            result.accountNumber = (String) data.get('accountFriendlyId');
        } catch (Exception e) {
            throw new InvalidEventException('Malformed event body');
        }

        if (String.isBlank(result.eventId) || String.isBlank(result.orderId)
                || String.isBlank(result.accountId) || result.occurredAt == null
                || !STATUSES.contains(result.status)) {
            throw new InvalidEventException('Missing or unknown values');
        }
        return result;
    }

    private static Map<String, Object> toMap(Object value) {
        return (Map<String, Object>) value;
    }
}