@isTest
private class AccountAnalyticsControllerTest {

    // Preaparation of general data
    @testSetup
    static void makeData(){
        List<Account> accs = new List<Account>();
        for(Integer i = 0; i < 15; i++) {
            accs.add(new Account(Name='Test Account ' + i));
        }
        insert accs;

        List<Opportunity> opps = new List<Opportunity>();
        List<OpportunityLineItem> olis = new List<OpportunityLineItem>();

        // Create priceboold and product
        Product2 prod = new Product2(Name='Test Product', IsActive=true);
        insert prod;

        Id pricebookId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pricebookId, 
            Product2Id = prod.Id, 
            UnitPrice = 1000, 
            IsActive = true
        );
        insert pbe;

        // Create two winning deals for the first 15 clients 
        for(Integer i = 0; i < 15; i++) {
            for (Integer j = 0; j < 2; j++) {
                Opportunity o = new Opportunity(
                    Name = 'Opp ' + i + '-' + j,
                    AccountId = accs[i].Id,
                    StageName = 'Closed Won',
                    Amount = (i + 1) * 1000, // Amount from 1000 to 15000
                    CloseDate = Date.today().addDays(-i)
                );
                opps.add(o);
            }
        }
        insert opps;

        // Create one product for each opportunity
        for (Opportunity o : opps) {
            olis.add(new OpportunityLineItem(
                OpportunityId = o.Id,
                PricebookEntryId = pbe.Id,
                Quantity = 1,
                UnitPrice = o.Amount
            ));
        }
        insert olis;
    }

    // Basic loading without filters
    @isTest
    static void testGetAccountAnalytics_NoFilters() {
        Test.startTest();
        // Requesting the first page (10 records)
        List<AccountAnalyticsController.AccountWrapper> result = AccountAnalyticsController.getAccountAnalytics(null, '', null, 1, 10);
        Test.stopTest();

        // 10 clients should return
        System.assertEquals(10, result.size(), 'Should return first 10 accounts.');
        // Check the first one (2 opportunity)
        System.assertEquals(2, result[0].opportunityCount, 'First account should have 2 opps.');
    }

    // Filter by name
    @isTest
    static void testGetAccountAnalytics_SearchKey() {
        Test.startTest();
        // Looking for clients who have "1" in their name (Test Account 1, 10, 11, ...)
        List<AccountAnalyticsController.AccountWrapper> result = AccountAnalyticsController.getAccountAnalytics(null, '1', null, 1, 10);
        Test.stopTest();

        // There should be records found: Test Account 1, 10, 11, 12, 13, 14, 15...
        System.assert(result.size() > 0, 'Should find accounts with "1" in the name.');
        System.assert(result[0].accountName.contains('1'), 'Account name should contain the search key.');
    }

    // Filter by amount
    @isTest
    static void testGetAccountAnalytics_MinAmount() {
        // The thenh clients (index 9) the sum 2 * (9+1)*1000 = 20000
        Test.startTest();
        List<AccountAnalyticsController.AccountWrapper> result = AccountAnalyticsController.getAccountAnalytics(null, '', 20000, 1, 10);
        Test.stopTest();
        
        System.assert(result.size() > 0, 'Should find accounts with total amount >= 20000.');
        // We check that the sum of all found ones is indeed greater than or equal 20000
        for (AccountAnalyticsController.AccountWrapper aw : result) {
            System.assert(aw.totalAmount >= 20000, 'All returned accounts should meet the min amount criteria.');
        }
    }

    // Pagination
    @isTest
    static void testGetAccountAnalytics_Pagination() {
        Integer totalAccounts = [SELECT Count() FROM Account];
        Integer pageSize = 10;
        
        Test.startTest();
        // Request the second page
        List<AccountAnalyticsController.AccountWrapper> page2 = AccountAnalyticsController.getAccountAnalytics(null, '', null, 2, pageSize);
        Test.stopTest();
        
        Integer expectedCount;
        Integer remainingItems = totalAccounts - pageSize;
        
        if (remainingItems >= pageSize) {
            expectedCount = pageSize;
        } else {
            expectedCount = remainingItems;
        }

        // Five clients should return (since we habe a total of 15 clients with opp.)
        System.assertEquals(expectedCount, page2.size(), 'Page 2 should have 5 accounts.');
    }
    
    // Getting products for opportunity
    @isTest
    static void testGetOppProducts() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        
        Test.startTest();
        List<Map<String, Object>> products = AccountAnalyticsController.getOppProducts(opp.Id);
        Test.stopTest();
        
        // One product must be found
        System.assertEquals(1, products.size(), 'Should find 1 product for the opportunity.');
        System.assertEquals('Test Product', products[0].get('ProductName'), 'Product name is incorrect.');
    }
    
     @isTest
    static void testGetAccountAnalytics_RecordId() {
        // Take any account
        Account acc = [SELECT Id FROM Account LIMIT 1];
        
        Test.startTest();
        // Pass its ID as the first parameter
        List<AccountAnalyticsController.AccountWrapper> result = 
            AccountAnalyticsController.getAccountAnalytics(acc.Id, '', null, 1, 10);
        Test.stopTest();
        
        // Exactly one account must be returned
        System.assertEquals(1, result.size(), 'Should return exactly 1 account when recordId is provided.');
        System.assertEquals(acc.Id, result[0].accountId, 'Should return the requested account.');
    }
}