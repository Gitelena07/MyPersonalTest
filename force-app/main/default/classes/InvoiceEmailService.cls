global class InvoiceEmailService implements Messaging.InboundEmailHandler {
      
    private static final String WAITING_STAGE = 'Proposal/Price Quote';
    private static final String CLOSED_LOST_STAGE = 'Closed Lost';
    
    // (?i) - insensitive to register
    // \\b - searches for the whole word
    private static final Pattern REJECT_PATTERN = Pattern.compile('(?i)\\b(rejected|denied|refused|reject)\\b');
    private static final Pattern APPROVE_PATTERN = Pattern.compile('(?i)\\b(approved|accepted|confirmed|approve)\\b');
    
    // searches for options: INV-001, Invoice 001, INV: 001
    private static final Pattern INVOICE_PATTERN = Pattern.compile('(?i)(INV|INVOICE)[-\\s:]*(\\d+)');
    
    global Messaging.InboundEmailResult handleInboundEmail(Messaging.InboundEmail email, Messaging.InboundEnvelope envelope) {
        Messaging.InboundEmailResult result = new Messaging.InboundEmailResult();
        
        try {
            System.debug('Email received from: ' + envelope.fromAddress);
            
            // clearing the text from HTML-tags
            String emailBody = String.isNotBlank(email.plainTextBody) 
                ? email.plainTextBody 
                : (String.isNotBlank(email.htmlBody) ? stripHtmlTags(email.htmlBody) : '');
            
            if (String.isBlank(emailBody)) {
                result.success = true;
                return result;
            }
            
            // looking for the invoice number
            String invoiceNum = extractInvoiceNumber(email.subject);
            System.debug('Extracted Invoice Number: ' + invoiceNum); 
            
            if (String.isBlank(invoiceNum)) {
                System.debug('Invoice number not found in subject.');
                result.success = true;
                return result;
            }
            
            // looking for the opportunity 
                String searchStr = '%' + invoiceNum.replaceAll('[^0-9]', '') + '%';
            
            List<Opportunity> opps = [
                SELECT Id, StageName, Invoice_Number__c 
                FROM Opportunity 
                WHERE Invoice_Number__c LIKE :searchStr
                LIMIT 1
            ];
            
            if (opps.isEmpty()) {
                System.debug('Opportunity not found.');
                result.success = true;
                return result;
            }
            
            Opportunity opp = opps[0];
            System.debug('Current Stage: ' + opp.StageName);
            
            // 4. if opportunity - is waiting
            if (opp.StageName != WAITING_STAGE) {
                System.debug('Opportunity is not in waiting stage. No action taken.');
                result.success = true;
                return result;
            }
            
            // We define a new stage
            String newStage = determineNewStage(emailBody, opp.StageName);
            
            if (String.isNotBlank(newStage) && newStage != opp.StageName) {
                opp.StageName = newStage;
                update opp;
                System.debug('Success! Stage updated to: ' + newStage);
            }
            
            result.success = true;
            
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error processing email: ' + e.getMessage());
            result.success = false; 
        }
        
        return result;
    }
    
    // Checking if the deal is closed
    private Boolean isClosedStage(String stageName) {
        return stageName.contains('Closed') || stageName == 'Closed Won' || stageName == 'Closed Lost';
    }
    
    // Status selection logic
    private String determineNewStage(String emailBody, String currentStage) {
        if (REJECT_PATTERN.matcher(emailBody).find()) {
            return CLOSED_LOST_STAGE; // if reject -> lost
        } else if (APPROVE_PATTERN.matcher(emailBody).find()) {
            return getNextStage(currentStage);
        }
        return null;
    }
    
    // Getting the next step
    private String getNextStage(String currentStage) {
        List<Schema.PicklistEntry> stages = Opportunity.StageName.getDescribe().getPicklistValues();
        
        for (Integer i = 0; i < stages.size() - 1; i++) {
            if (stages[i].getValue() == currentStage) {
                return stages[i + 1].getValue();
            }
        }
        return null;
    }
    
    // Number extraction
    private String extractInvoiceNumber(String subject) {
        if (String.isBlank(subject)) return null;
        
        Matcher matcher = INVOICE_PATTERN.matcher(subject);
        if (matcher.find()) {
            // group(1) = INV, group(2) = 00005
            // Return a clean number for to search through the database using LIKE
            return matcher.group(1).toUpperCase() + '-' + matcher.group(2);
        }
        return null;
    }
    
    // Clear from HTML
    private String stripHtmlTags(String html) {
        if (String.isBlank(html)) return '';
        return html.replaceAll('<[^>]+>', ' ').replaceAll('\\s+', ' ').trim();
    }
}