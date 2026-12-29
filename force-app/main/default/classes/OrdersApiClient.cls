public inherited sharing class OrdersApiClient {
    public class ApiException extends Exception {
        public Integer statusCode;
        public String retryAfter;
    }

    public static Map<String, Object> getOrder(String id) {
        return get('/orders/' + EncodingUtil.urlEncode(id, 'UTF-8'));
    }

    public static Map<String, Object> getAccount(String id) {
        return get('/accounts/' + EncodingUtil.urlEncode(id, 'UTF-8'));
    }

    private static Map<String, Object> get(String path) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Orders_API' + path);
        req.setMethod('GET');
        req.setTimeout(10000);
        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            ApiException e = new ApiException('Orders API error on ' + path);
            e.statusCode = res.getStatusCode();
            e.retryAfter = res.getHeader('Retry-After');
            throw e;
        }
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }
}