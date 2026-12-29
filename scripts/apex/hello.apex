// Use .apex files to store anonymous Apex.
// You can execute anonymous Apex in VS Code by selecting the
//     apex text and running the command:
//     SFDX: Execute Anonymous Apex with Currently Selected Text
// You can also execute the entire file by running the command:
//     SFDX: Execute Anonymous Apex with Editor Contents

System.debug('RESULT ' + OrdersSignatureVerifier.isValid(
    Blob.valueOf('{"type":"order.sent","orderId":"ord_77d1e9"}'),
    'e9f841c75a7b02fedc3cf9a4aee117ffd9b7e795f935e8c92667c2f3a8be6507'
));