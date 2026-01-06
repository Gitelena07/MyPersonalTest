public class InvoicePDFController {
    
    // Variable for the page
    public Opportunity opp {get;set;}
    public List<OpportunityLineItem> lines {get;set;}
    public OpportunityContactRole primaryContact {get;set;}
    private static Organization cachedOrgInfo;
    @TestVisible private static Boolean forceDraftMode = false;
    @TestVisible private static String templateName = 'Invoice_Email_Template';
    
    // Cashing of organization information
    public Organization orgInfo {
        get {
            if (orgInfo == null) {
                orgInfo = [SELECT Name, Street, City, State, PostalCode, Country FROM Organization LIMIT 1];
            }
            return orgInfo;
        }
        private set;
    }

    // --- Constructor ---
    //  addFields for reliability and a separate query for children
    public InvoicePDFController(ApexPages.StandardController stdController) {
        // PDF firlds that may not be included in the standard set
        if (!Test.isRunningTest()) {
            stdController.addFields(new List<String>{
                'Name', 'Amount', 'Owner.Name', 'Invoice_Number__c', 'CloseDate', 'Account.Name'
            });
        }
        
        this.opp = (Opportunity)stdController.getRecord();
        Id oppId = this.opp.Id;
        
        // Requesting related lists (Products and Contacts)
        Opportunity childData = [
            SELECT Id,
                (SELECT Product2.Name, Quantity, UnitPrice, TotalPrice FROM OpportunityLineItems),
                (SELECT Contact.Name, Contact.Phone, Contact.Email, Contact.Account.Name 
                 FROM OpportunityContactRoles 
                 WHERE IsPrimary = true 
                 LIMIT 1)
            FROM Opportunity 
            WHERE Id = :oppId
        ];
        
        this.lines = childData.OpportunityLineItems;
        if (!childData.OpportunityContactRoles.isEmpty()) {
            this.primaryContact = childData.OpportunityContactRoles[0];
        }
    }

    // --- Generate PDF ---
    @AuraEnabled
    public static String attachPdfToOpportunity(Id oppId) {
        System.debug('--- START Generate Invoice ---');
            if (String.isBlank(oppId)) {
                throw new AuraHandledException('Error: Opportunity ID is null.'); 
        } 
        try {
            List<Opportunity> opps = [SELECT Invoice_Number__c FROM Opportunity WHERE Id = :oppId LIMIT 1];
            if (opps.isEmpty()) throw new AuraHandledException('Error: Opportunity record not found.');
            Opportunity opp = opps[0];
 
            // File name: either a real number or a DRAFT with a timestamp
            Boolean useRealNumber = (opp.Invoice_Number__c != null && !forceDraftMode);
            String pdfName = useRealNumber ? opp.Invoice_Number__c : 'INV-DRAFT-' + System.currentTimeMillis();
            String fileName = pdfName + '.pdf';

            PageReference pdfPage = Page.InvoicePage;
            pdfPage.getParameters().put('id', oppId);
            
            Blob pdfContent;
            if (Test.isRunningTest()) { 
                pdfContent = Blob.valueOf('Test PDF');
            } else {
                pdfContent = pdfPage.getContentAsPDF();
            }

            // Search for duplicates
            // If it's a draft, create a new one.
            // If this is a real number, we update the version.
            
            Id existingDocId = null;
            
            // For versioning we are looking for a file with the same name. 
            List<ContentDocumentLink> existingLinks = [
                SELECT ContentDocumentId 
                FROM ContentDocumentLink 
                WHERE LinkedEntityId = :oppId 
                AND ContentDocument.Title = :pdfName 
                LIMIT 1
            ];

            if (!existingLinks.isEmpty()) {
                existingDocId = existingLinks[0].ContentDocumentId;
            }

            ContentVersion cv = new ContentVersion();
            cv.Title = pdfName;       
            cv.PathOnClient = fileName; 
            cv.VersionData = pdfContent;
            
            if (existingDocId != null) {
                cv.ContentDocumentId = existingDocId;
            }
            insert cv;

            if (existingDocId == null) {
                Id conDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
                ContentDocumentLink cdl = new ContentDocumentLink();
                cdl.LinkedEntityId = oppId;
                cdl.ContentDocumentId = conDocId;
                cdl.ShareType = 'V';
                insert cdl;
            }

            return 'Success';
            
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
    
    // --- Prepearing data for letter ---
    @AuraEnabled(cacheable=true)
    public static Map<String, String> getEmailData(Id oppId) {
        Map<String, String> result = new Map<String, String>();
        try {
            Opportunity opp = [
                SELECT Invoice_Number__c, 
                       (SELECT Contact.Email, Contact.Name FROM OpportunityContactRoles WHERE IsPrimary = true LIMIT 1)
                FROM Opportunity 
                WHERE Id = :oppId 
                LIMIT 1
            ];
            
            String invoiceNum = (opp.Invoice_Number__c != null) ? opp.Invoice_Number__c : '';
            
            // Contact details
            String contactEmail = '';
            String contactName = '';
            if (!opp.OpportunityContactRoles.isEmpty()) {
                contactEmail = opp.OpportunityContactRoles[0].Contact.Email;
                contactName = opp.OpportunityContactRoles[0].Contact.Name;
            }

            // Sample
            List<EmailTemplate> templates = [SELECT Subject, Body FROM EmailTemplate WHERE DeveloperName = :templateName LIMIT 1];
            if (templates.isEmpty()) throw new AuraHandledException('Email Template not found.');
            EmailTemplate temp = templates[0];
            
            // Substituting the number into the subject and body
            String displayNum = (String.isNotBlank(invoiceNum) && !forceDraftMode) ? invoiceNum : 'DRAFT';
            
            String subject = temp.Subject.contains('{INV_NUMBER}') 
                ? temp.Subject.replace('{INV_NUMBER}', displayNum) 
                : temp.Subject + ' ' + displayNum;
                
            String body = (temp.Body != null && temp.Body.contains('{INV_NUMBER}'))
                ? temp.Body.replace('{INV_NUMBER}', displayNum)
                : temp.Body;
            
            // File search for preview
            String searchPattern;
            if (String.isNotBlank(invoiceNum) && !forceDraftMode) {
                searchPattern = invoiceNum; // Looking for an exact match: INV-00001
            } else {
                searchPattern = 'INV-DRAFT%'; // looking for any draft
            }

            String fileId = '';
            List<ContentDocumentLink> links = [
                SELECT ContentDocumentId 
                FROM ContentDocumentLink 
                WHERE LinkedEntityId = :oppId 
                AND ContentDocument.Title LIKE :searchPattern
                AND ContentDocument.FileExtension = 'pdf'
                ORDER BY ContentDocument.CreatedDate DESC // We take the freshest of the suitable ones
                LIMIT 1
            ];
            
            if (!links.isEmpty()) {
                fileId = links[0].ContentDocumentId;
            }

            result.put('email', contactEmail);
            result.put('name', contactName); 
            result.put('subject', subject);
            result.put('body', body); 
            result.put('fileId', fileId);    
            
            return result;
                  
        }  catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // --- secure email sending  ---
    // looking file ourselves
    @AuraEnabled
    public static String sendEmail(Id oppId, String emailTo, String subject, String body) {
        try {
            // looking for a file on the server (number or draft)
            Opportunity opp = [SELECT Invoice_Number__c FROM Opportunity WHERE Id = :oppId LIMIT 1];
            String invoiceNum = opp.Invoice_Number__c;
            
            String searchPattern;
            if (String.isNotBlank(invoiceNum) && !forceDraftMode) {
                searchPattern = invoiceNum; 
            } else {
                searchPattern = 'INV-DRAFT%'; 
            }
            
            List<ContentDocumentLink> links = [
                SELECT ContentDocument.LatestPublishedVersionId 
                FROM ContentDocumentLink 
                WHERE LinkedEntityId = :oppId 
                AND ContentDocument.Title LIKE :searchPattern
                AND ContentDocument.FileExtension = 'pdf'
                ORDER BY ContentDocument.CreatedDate DESC 
                LIMIT 1
            ];
            
            if (links.isEmpty()) {
                throw new AuraHandledException('Invoice PDF not found. Please generate it first.');
            }
            
            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new List<String>{emailTo});
            mail.setReplyTo('invoicereplyhandler@l-2a3o2wihugimfuuvxf2vi0gszelzuanq5vn0qdzl43w45wljuk.g5-jl5heag.ind168.apex.salesforce.com');
           	mail.setSenderDisplayName('Success Motor Invoicing');
            mail.setSubject(subject);
            mail.setPlainTextBody(body);
            mail.setEntityAttachments(new List<Id>{links[0].ContentDocument.LatestPublishedVersionId});
            
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{mail});
            
            return 'Success';
            
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}