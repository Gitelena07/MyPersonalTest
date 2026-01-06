@isTest
private class InvoiceEmailServiceTest {
    
    @testSetup
    static void makeData() {
        Opportunity opp = new Opportunity(
        Name = 'Test opp for email',
        StageName = 'Proposal/Price Quote',
        CloseDate = Date.today()
        );
        insert opp;
    }
    
    @isTest
    static void testApproveOpportunityStageUpdate() {
        Opportunity opp = [SELECT Id, Invoice_Number__c, StageName FROM Opportunity LIMIT 1];
        
        InvoiceEmailService service = new InvoiceEmailService();
        
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        // use the number of the existing opportunity
        email.subject = 'RE: Your Invoice ' + opp.Invoice_Number__c;
        email.plainTextBody = 'This looks great, it is approved!';
        
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        envelope.fromAddress = 'customer@example.com';
        
        Test.startTest();
        Messaging.InboundEmailResult result = service.handleInboundEmail(email, envelope);
        Test.stopTest();
        
        //check result
        System.assert(result.success, 'Email service should return success.');
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Negotiation/Review', updatedOpp.StageName, 'Opportunity stage should have been moved to the next one.');
    }
    
    // reject opportunity
    @isTest
    static void testRejectOpportunityStageUpdate() {
        Opportunity opp = [SELECT Id, Invoice_Number__c, StageName FROM Opportunity LIMIT 1];

        System.debug('TEST: Working with Opportunity ID: ' + opp.Id);
        
        InvoiceEmailService service = new InvoiceEmailService();
        Messaging.InboundEmail email = new Messaging.InboundEmail();

        //add the number of the existing opportunity
        email.subject = 'Invoice ' + opp.Invoice_Number__c;
        email.plainTextBody = 'Sorry, this has been rejected by management.';
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        envelope.fromAddress = 'customer@example.com';
        
        Test.startTest();
        service.handleInboundEmail(email, envelope);
        Test.stopTest();
        
        //check result
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.debug('TEST: Final Stage is: ' + updatedOpp.StageName);
        System.assertEquals('Closed Lost', updatedOpp.StageName, 'Opportunity stage should be Closed Lost on rejection.');
    }
    
    @isTest
    static void testNoActionOnWrongStage() {
      
        Opportunity opp = [SELECT Id, Invoice_Number__c, StageName FROM Opportunity LIMIT 1];

        opp.StageName = 'Closed Won';
        update opp;

        // action 
        InvoiceEmailService service = new InvoiceEmailService();
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        
        email.subject = 'Invoice ' + opp.Invoice_Number__c + ' approved.';
        email.plainTextBody = 'We approve this!';
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        
        Test.startTest();
        service.handleInboundEmail(email, envelope);
        Test.stopTest();

        // check result
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        // check stage
        System.assertEquals('Closed Won', updatedOpp.StageName, 'Opportunity stage should not change if it is not in the waiting stage.');
    }
    
    // letter without an invoice number
    @isTest
    static void testEmailWithoutInvoiceNumber() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        InvoiceEmailService service = new InvoiceEmailService();
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.subject = 'RE: Your request'; // Тема БЕЗ номера
        email.plainTextBody = 'This is approved.';
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        
        Test.startTest();
        service.handleInboundEmail(email, envelope);
        Test.stopTest();

        // need to make sure that the status of deal has not changed
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Proposal/Price Quote', updatedOpp.StageName, 'Stage should not change if invoice number is missing.');
    }
    
    // HTML - blank email body
    @isTest
    static void testHtmlAndBlankEmailBody() {
        Opportunity opp = [SELECT Id, Invoice_Number__c FROM Opportunity LIMIT 1];
        InvoiceEmailService service = new InvoiceEmailService();
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.subject = 'Invoice ' + opp.Invoice_Number__c;
        
        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        envelope.fromAddress = 'customer@example.com';
        // imitate HTML-email
        email.htmlBody = '<html><body>approved</body></html>';
        email.plainTextBody = ''; // plain text is empty

        // Действие для HTML
        Test.startTest();
        service.handleInboundEmail(email, envelope);

        // checking HTML-body was  processed
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Negotiation/Review', updatedOpp.StageName, 'Stage should update from HTML body.');
        
        // checking the empty body
        email.htmlBody = '';
        email.plainTextBody = '';
        
        service.handleInboundEmail(email, envelope);
        Test.stopTest();

        // the status of deal has not changed
        updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Negotiation/Review', updatedOpp.StageName, 'Stage should not change for blank email.');
    }
    
    @isTest
    static void testEmailWithoutKeywords() {
        Opportunity opp = [SELECT Id, Invoice_Number__c FROM Opportunity LIMIT 1];
        InvoiceEmailService service = new InvoiceEmailService();
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.subject = 'Invoice ' + opp.Invoice_Number__c;
        email.plainTextBody = 'Hello, just checking in on the status.'; // no keywords

        Messaging.InboundEnvelope envelope = new Messaging.InboundEnvelope();
        envelope.fromAddress = 'customer@example.com';
        
        Test.startTest();
        service.handleInboundEmail(email, envelope);
        Test.stopTest();
        
       
        // the status of deal has not changed
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Proposal/Price Quote', updatedOpp.StageName, 'Stage should not change if no keywords are present.');
    }
 }