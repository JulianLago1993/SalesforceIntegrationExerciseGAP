@RestResource(urlMapping='/orders/events')
global with sharing class OrderEventsResource {
@HttpPost
global static void receive() {
    RestRequest req = RestContext.request;
    Boolean valid = OrdersSignatureVerifier.isValid(
        req.requestBody, getHeader(req, 'Orders-Signature')
    );
    RestContext.response.statusCode = valid ? 200 : 401;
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