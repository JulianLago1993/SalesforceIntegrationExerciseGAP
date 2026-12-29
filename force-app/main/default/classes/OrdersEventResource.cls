@RestResource(urlMapping='/orders/events')
global with sharing class OrdersEventResource {
    @HttpPost
    global static void receive() {
        RestRequest req = RestContext.request;
        Boolean valid = OrdersSignatureVerifier.isValid(
            req.requestBody, getHeader(req, 'Orders-Signature')
        );
        if (!valid) {
            RestContext.response.statusCode = 401;
            return;
        }
        try {
            OrdersEventPayload payload =
                OrdersEventPayload.parse(req.requestBody.toString());
            OrdersEventService.process(new List<OrdersEventPayload>{ payload }
);
            RestContext.response.statusCode = 200;
        } catch (OrdersEventPayload.InvalidEventException e) {
            RestContext.response.statusCode = 400;
        }
    }

    private static String getHeader(RestRequest req, String name) {
        for (String key : req.headers.keySet()) {
            if (key.equalsIgnoreCase(name)) {
                return req.headers.get(key);
            }
        }
        return null;
    }
}