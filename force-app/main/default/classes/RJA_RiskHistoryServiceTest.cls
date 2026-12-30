/**
 * Tests for RJA_RiskHistoryService. Field history rows are not written in unit tests,
 * so they are built in memory by RJA_TestDataFactory.buildHistoryRow.
 */
@IsTest
private class RJA_RiskHistoryServiceTest {

    @IsTest
    static void noHistoryGivesNull() {
        Account acct = RJA_TestDataFactory.createAccount();
        PartyProfile profile = RJA_TestDataFactory.buildProfile(acct.Id, 'Low', 'Rare');
        insert profile;
        // Unit tests never produce history rows, so this runs the real query and finds nothing.
        Assert.isNull(RJA_RiskHistoryService.getLastChange(profile.Id));
    }

    @IsTest
    static void lastChangeGroupsRowsFromTheSameSave() {
        Id userId = UserInfo.getUserId();
        Datetime newest = Datetime.now();
        Datetime older = newest.addDays(-2);
        RJA_RiskHistoryService.mockHistory = new List<Map<String, Object>>{
            RJA_TestDataFactory.buildHistoryRow('rja_riskrating__c', 'Low', 'High', newest, userId, 'Pat Analyst'),
            RJA_TestDataFactory.buildHistoryRow('rja_riskimpact__c', 'Low', 'High', newest, userId, 'Pat Analyst'),
            RJA_TestDataFactory.buildHistoryRow('rja_riskrating__c', 'Low', 'High', newest, userId, 'Pat Analyst'), // duplicate field in one save
            RJA_TestDataFactory.buildHistoryRow('rja_risklikelihood__c', 'Rare', 'Frequent', newest, userId, 'Pat Analyst'),
            RJA_TestDataFactory.buildHistoryRow('rja_riskrating__c', 'Med/High', 'Low', older, userId, 'Pat Analyst'), // earlier save
            RJA_TestDataFactory.buildHistoryRow('rja_riskimpact__c', 'Low', 'Medium', newest, Id.valueOf('005000000000001AAA'), 'Someone Else') // different user
        };

        RJA_RiskHistoryService.ChangeSet change = RJA_RiskHistoryService.getLastChange(null);

        Assert.areEqual('Pat Analyst', change.changedBy);
        Assert.areEqual(newest, change.changedAt);
        Assert.areEqual(3, change.items.size());
        // Display order: likelihood, impact, rating.
        Assert.areEqual('Risk Likelihood', change.items[0].label);
        Assert.areEqual('Rare', change.items[0].oldValue);
        Assert.areEqual('Frequent', change.items[0].newValue);
        Assert.areEqual('rja_riskimpact__c', change.items[1].field);
        Assert.areEqual('Risk Rating', change.items[2].label);
        Assert.areEqual('Low', change.items[2].oldValue);
    }

    @IsTest
    static void applyOldValuesRestoresFieldsAndDefaultsBlankToDash() {
        RJA_RiskHistoryService.ChangeSet change = new RJA_RiskHistoryService.ChangeSet();
        RJA_RiskHistoryService.ChangeItem restored = new RJA_RiskHistoryService.ChangeItem();
        restored.field = 'rja_riskimpact__c';
        restored.oldValue = 'Medium';
        RJA_RiskHistoryService.ChangeItem wasEmpty = new RJA_RiskHistoryService.ChangeItem();
        wasEmpty.field = 'rja_risklikelihood__c';
        wasEmpty.oldValue = null;
        change.items.add(restored);
        change.items.add(wasEmpty);

        PartyProfile profile = RJA_TestDataFactory.buildProfile(null, 'High', 'Frequent');
        RJA_RiskHistoryService.applyOldValues(profile, change);

        Assert.areEqual('Medium', profile.rja_riskimpact__c);
        Assert.areEqual('-', profile.rja_risklikelihood__c);
    }
}
