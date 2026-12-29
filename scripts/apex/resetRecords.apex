delete [SELECT Id FROM Order_Event__c];
delete [SELECT Id FROM Order__c];
delete [SELECT Id FROM Account WHERE Orders_Id__c != null];