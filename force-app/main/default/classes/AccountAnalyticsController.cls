public with sharing class AccountAnalyticsController {
    
    private static final String CLOSED_WON_STAGE = 'Closed Won';
    private static final Integer DEFAULT_PAGE_SIZE = 10;
    
    // --- WRAPPERS ---
    public class AccountWrapper {
        @AuraEnabled public String accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public Integer opportunityCount;
        @AuraEnabled public List<OpportunityData> opportunities;
        @AuraEnabled public String accordionLabel;

        public AccountWrapper(Account acc, Decimal total, List<OpportunityData> opps) {
            this.accountId = acc.Id;
            this.accountName = acc.Name;
            this.totalAmount = total != null ? total.setScale(2) : 0;
            this.opportunityCount = opps.size();
            this.opportunities = opps;
            this.accordionLabel = acc.Name + ' (Total Closed: $' + this.totalAmount + ')';
        }
    }

    public class OpportunityData {
        @AuraEnabled public String id;
        @AuraEnabled public String name;
        @AuraEnabled public String nameUrl;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Date closeDate;
        @AuraEnabled public Date createdDate;

        public OpportunityData(Opportunity opp) {
            this.id = opp.Id;
            this.name = String.isNotBlank(opp.Name) ? opp.Name : 'Unnamed';
            this.nameUrl = '/' + opp.Id;
            this.amount = opp.Amount != null ? opp.Amount.setScale(2) : 0;
            this.closeDate = opp.CloseDate;
            this.createdDate = opp.CreatedDate.date(); 
        }
    }

    // The main method (no cacheable=true)
    @AuraEnabled
    public static List<AccountWrapper> getAccountAnalytics(
        Id recordId, 
        String searchKey, 
        Decimal minAmount, 
        Integer pageNumber, 
        Integer pageSize
    ) {

        System.debug('--- ANALYTICS REQUEST ---');
        System.debug('Search Key: ' + searchKey);
        System.debug('Min Amount: ' + minAmount);
        
        pageSize = (pageSize != null && pageSize > 0) ? pageSize : DEFAULT_PAGE_SIZE;
        pageNumber = (pageNumber != null && pageNumber > 0) ? pageNumber : 1;
        
        List<AccountWrapper> allFilteredResults = new List<AccountWrapper>();
        
        try {
            // Form a request
            String query = 'SELECT Id, Name, ' +
                           '(SELECT Id, Name, Amount, CloseDate, CreatedDate ' +
                           'FROM Opportunities ' +
                           'WHERE IsClosed = true AND StageName = :CLOSED_WON_STAGE ' +
                           'ORDER BY CloseDate DESC LIMIT 50) ' + 
                           'FROM Account ';
            
            List<String> conditions = new List<String>();
            
            // If on the post page - filter by ID
            if (recordId != null) {
                conditions.add('Id = :recordId');
            } 
            // If on the tab - search by name
            else if (String.isNotBlank(searchKey)) {
                String key = '%' + searchKey + '%';
                conditions.add('Name LIKE :key');
            }
            
            if (!conditions.isEmpty()) {
                query += 'WHERE ' + String.join(conditions, ' AND ');
            }
            
            query += ' ORDER BY Name LIMIT 200'; 
            
            List<Account> accounts = Database.query(query);
            
            // Processing and filtering by amount
            for (Account acc : accounts) {
                Decimal sum = 0;
                List<OpportunityData> oppDataList = new List<OpportunityData>();
                
                if (acc.Opportunities != null) {
                    for (Opportunity opp : acc.Opportunities) {
                        sum += (opp.Amount != null ? opp.Amount : 0);
                        oppDataList.add(new OpportunityData(opp));
                    }
                }
                
                // The main filter
                // If a min amount is set AND the current amount is less AND we art not on the record page - skip it
                if (minAmount != null && sum < minAmount && recordId == null) {
                    continue; 
                }
                
                allFilteredResults.add(new AccountWrapper(acc, sum, oppDataList));
            }
            
            // Manual pagination
            List<AccountWrapper> pagedResult = new List<AccountWrapper>();
            Integer startIndex = (pageNumber - 1) * pageSize;
            Integer endIndex = startIndex + pageSize;
            
            if (startIndex < allFilteredResults.size()) {
                if (endIndex > allFilteredResults.size()) {
                    endIndex = allFilteredResults.size();
                }
                for (Integer i = startIndex; i < endIndex; i++) {
                    pagedResult.add(allFilteredResults[i]);
                }
            }
            
            return pagedResult;
            
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
    
    // Method for goods (cacheable = true -> rarely change)
    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> getOppProducts(Id oppId) {
        List<Map<String, Object>> result = new List<Map<String, Object>>();
        for (OpportunityLineItem item : [SELECT Id, Product2.Name, Quantity, UnitPrice, TotalPrice FROM OpportunityLineItem WHERE OpportunityId = :oppId]) {
            result.add(new Map<String, Object>{
                'Id' => item.Id,
                'ProductName' => item.Product2 != null ? item.Product2.Name : 'Unknown',
                'Quantity' => item.Quantity,
                'UnitPrice' => item.UnitPrice,
                'TotalPrice' => item.TotalPrice
            });
        }
        return result;
    }
}