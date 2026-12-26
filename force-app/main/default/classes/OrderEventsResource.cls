@RestResource(urlMapping='/orders/events')
global with sharing class OrderEventsResource {
    @HttpPost
    global static void receive() {
        RestContext.response.statusCode = 200;
    }
}