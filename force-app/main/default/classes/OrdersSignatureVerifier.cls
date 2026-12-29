public inherited sharing class OrdersSignatureVerifier {
    public class ConfigException extends Exception {}

    public static Boolean isValid(Blob body, String signature) {
        Orders_Config__mdt config = Orders_Config__mdt.getInstance('Default');
        if (config == null || String.isBlank(config.Shared_Secret__c)) {
            throw new ConfigException('Orders shared secret is not configured');
        }
        if (body == null || String.isBlank(signature)) {
            return false;
        }
        Blob mac = Crypto.generateMac(
            'HmacSHA256', body, Blob.valueOf(config.Shared_Secret__c)
        );
        return EncodingUtil.convertToHex(mac).equalsIgnoreCase(signature);
    }
}