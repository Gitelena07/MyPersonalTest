@isTest
private class InvoicePDFControllerTest {
    @testSetup
    static void makeData() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity
            (
        Name = 'Test Opp',
        AccountId = acc.Id,
        StageName = 'Prospecting',
        CloseDate = Date.today()
        );
        insert opp;
        
        Contact con = new Contact
            (
            LastName = 'Test Contact', 
            AccountId = acc.Id,
            Email = 'test@example.com'
            );
        insert con;
        
        OpportunityContactRole ocr = new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId = con.Id,
            IsPrimary = true
            );
        insert ocr;
        
        Product2 prod = new Product2(Name = 'Test Product', IsActive = true);
        insert prod;
        
        Id pricebookId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
        Pricebook2Id = pricebookId,
            Product2Id = prod.Id,
            UnitPrice = 100,
            IsActive = true
        );
        insert pbe;
        
        OpportunityLineItem oli = new OpportunityLineItem(
        OpportunityId = opp.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 3,
            TotalPrice = 300
        );
        insert oli;
        
        System.runAs(new User(Id = UserInfo.getUserId())) {
      	EmailTemplate template = new EmailTemplate 
            (
            DeveloperName = 'Invoice_Email_Template',
            TemplateType = 'Text',
            Name = 'Invoice Template',
            Subject = 'Invoice for : {INV_NUMBER}',
            Body = 'Please see attached invoice {INV_NUMBER}',
            IsActive = true,
            FolderId = UserInfo.getUserId()
            );
        insert template;
        }
    }
    
    //Successful PDF generation
    @isTest
    static void testAttachPdfToOpportunity_Success() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Test.startTest();
        String result = InvoicePDFController.attachPdfToOpportunity(opp.Id);     
        Test.stopTest();
        
        System.assertEquals('Success', result, 'Method should return Success string');
        
        List<ContentDocumentLink> links = [SELECT ContentDocumentId 
                                           FROM ContentDocumentLink 
                                           WHERE LinkedEntityId = :opp.Id];
        System.assertEquals(1, links.size(), 'A file should have been linked to the Opportunity.');       
    }
    
    // Check errors (catch/null)
    @isTest
    static void testErrorScenarios() {
        Test.startTest();
        try {
            InvoicePDFController.attachPdfToOpportunity(null);
            System.assert(false, 'Should have thrown exception for null ID');    
        } catch (Exception e) {
            String msg = e.getMessage();
            System.assert(msg.contains('Opportunity ID is null') || msg.contains('Script-thrown'), 'Error message mismatch. Actual: ' + msg);
        }
        
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Id validId = opp.Id;
        delete opp;
        try {
            InvoicePDFController.attachPdfToOpportunity(validId);
            System.assert(false, 'Should have trown exception for fake ID');            
        } catch (Exception e) {
            System.assert(true, 'Exception caught successfully.');
        }
        Test.stopTest();
    }
   
    // DRAFT (else - searchPattern = 'INV-DRAFT%)
    @isTest
    static void testDraftScenarios() {
        Opportunity opp = [SELECT Id, Invoice_Number__c 
                           FROM Opportunity 
                           LIMIT 1];
        InvoicePDFController.forceDraftMode = true;
        
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        
        Test.startTest();
        Map<String, String> emailData = InvoicePDFController.getEmailData(opp.Id);
        System.assertNotEquals(null, emailData.get('fileId'), 'Should find DRAFT file.');
        System.assert(emailData.get('subject').contains('DRAFT'), 'Subject should contain DRAFT.');
        String result = InvoicePDFController.sendEmail(opp.Id, 'test@test.com', 'Subj', 'Body');
        System.assertEquals('Success', result);
        Test.stopTest();
    }
    
    //Exception coverage
    @isTest
    static void testMissingTemplate() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        /*EmailTemplate t = [SELECT Id FROM EmailTemplate 
                           WHERE DeveloperName = 'Invoice_Email_Template'
                           LIMIT 1];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            t.DeveloperName = 'Non_Existent_Template_Name';
*/
        InvoicePDFController.templateName = 'Non_Existent_Template_Name';
        
        Test.startTest();
        try {
            InvoicePDFController.getEmailData(opp.Id);
            
            System.assert(false, 'Should throw exception when template missing');
        } catch (Exception e) {
            String msg = e.getMessage();
            System.assert(msg.contains('Email Template not found.') ||
                          msg.contains('Script-thrown exception'), 'Exception caught: ' + msg);
        }
        Test.stopTest();
    }
    
    
    //Visualforce
    @isTest
    static void testVisualforceController() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        PageReference pageRef = Page.InvoicePage;
        pageRef.getParameters().put('id', opp.Id);
        Test.setCurrentPage(pageRef);
        
        ApexPages.StandardController stdController = new ApexPages.StandardController(opp);
        
        Test.startTest();
        InvoicePDFController controller = new InvoicePDFController(stdController);
        Organization org = controller.orgInfo;
        Test.stopTest();
        
        System.assertNotEquals(null, controller.opp, 'Opportunity should be loaded.');
        System.assertNotEquals(null, controller.lines, 'Lines should be loaded.');
        System.assertNotEquals(null, controller.primaryContact, 'Primary contact should be loaded.');
        System.assertNotEquals(null, org, 'Organization info should be loaded.');
    }
    
    @isTest
    static void testAttachPdfToOpportunity() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        
        Test.startTest();
        String result = InvoicePDFController.attachPdfToOpportunity(opp.Id);
        Test.stopTest();
        
        System.assertEquals('Success', result, 'Method should return Success string.');
        
        List<ContentDocumentLink> links = [SELECT ContentDocumentId 
                                           FROM ContentDocumentLink 
                                           WHERE LinkedEntityId = :opp.Id];
        System.assertEquals(1, links.size(), 'A file shold have been linked to the Opportunity.');
    }
    
    // Version
    @isTest
    static void testVersioningLogic() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Test.startTest();
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        Test.stopTest();
        
        List<ContentDocumentLink> links = [SELECT ContentDocumentId 
                                          FROM ContentDocumentLink WHERE LinkedEntityId = :opp.Id];
        System.assertEquals(1, links.size(), 'Should create new version, not new link.');
    }
    
    //Prepearing data for email
    @isTest
    static void testGetEmailData() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        
        Test.startTest();
        Map<String, String> emailData = InvoicePDFController.getEmailData(opp.Id);
        Test.stopTest();
        
        //check key/value
   		System.assertNotEquals(null, emailData, 'Email data map should not be null');
        System.assertEquals('test@example.com', emailData.get('email'), 'Incorrect contact email retrieved.');
        String subject = emailData.get('subject');
        System.assert(String.isNotBlank(subject), 'Subject should be generated.');
        System.assertNotEquals(null, emailData.get('fileId'), 'File ID should have been found.');        
    }
    
    // Exception (no contact, address)
    @isTest
static void testGetEmailData_NoPrimaryContact() {
    // Удаляем primary contact role
    delete [SELECT Id FROM OpportunityContactRole];
    
    Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
    
    Test.startTest();
    Map<String, String> emailData = InvoicePDFController.getEmailData(opp.Id);
    Test.stopTest();
    
    System.assertEquals('', emailData.get('email'), 'Email should be empty');
    System.assertEquals('', emailData.get('name'), 'Name should be empty');
}
    
    //sending email
    @isTest
    static void testSendEmail() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        
        Test.startTest();
        String result = InvoicePDFController.sendEmail(
        opp.Id,
            'recipient@test.com',
            'Test subject',
            'Test body'
        );
        Test.stopTest();
        
        System.assertEquals('Success', result, 'Send email method should return Success.');
    }
    
    // File not found when sending 
    @isTest
    static void testSendEmail_NoFileExists() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        delete [SELECT Id FROM ContentDocumentLink WHERE LinkedEntityId = :opp.Id];
        
        Test.startTest();
        try {
            InvoicePDFController.sendEmail(opp.Id, 'test@test.com', 'Subj', 'Body');
        System.assert(false, 'Error was expected but not thrown.');
        } catch (Exception e) {
            System.assert(true);
        }
        Test.stopTest();
    }
    
    // Generic catch in sendEmail
    @isTest
    static void testSendEmail_GenericError() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        InvoicePDFController.attachPdfToOpportunity(opp.Id);
        
        Test.startTest();
        try {
            InvoicePDFController.sendEmail(opp.Id, null, 'Subj', 'Body');
            System.assert(false, 'Should throw exception due to invalid email.');
        } catch (Exception e) {
            System.assert(true, 'Generic exception caught.');
        }
        Test.stopTest();

    }

}