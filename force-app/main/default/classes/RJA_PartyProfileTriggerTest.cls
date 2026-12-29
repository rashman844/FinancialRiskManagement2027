/**
 * Tests for RJA_PartyProfileTrigger and RJA_PartyProfileTriggerHandler.
 */
@IsTest
private class RJA_PartyProfileTriggerTest {

    @TestSetup
    static void setup() {
        RJA_TestDataFactory.createAccount();
    }

    private static Id accountId() {
        return [SELECT Id FROM Account LIMIT 1].Id;
    }

    @IsTest
    static void insertSetsRating() {
        PartyProfile profile = RJA_TestDataFactory.buildProfile(accountId(), 'Med/High', 'Likely');
        insert profile;
        Assert.areEqual('High', [SELECT rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id].rja_riskrating__c);
    }

    @IsTest
    static void insertWithoutInputsGivesDash() {
        PartyProfile profile = new PartyProfile(Name = 'Blank', AccountId = accountId());
        insert profile;
        PartyProfile saved = [SELECT rja_riskimpact__c, rja_risklikelihood__c, rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id];
        // Picklists default to "-", and so must the rating.
        Assert.areEqual('-', saved.rja_riskimpact__c);
        Assert.areEqual('-', saved.rja_risklikelihood__c);
        Assert.areEqual('-', saved.rja_riskrating__c);
    }

    @IsTest
    static void changingInputsRecalculatesRating() {
        PartyProfile profile = RJA_TestDataFactory.buildProfile(accountId(), 'Low', 'Rare');
        insert profile;
        Assert.areEqual('Low', [SELECT rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id].rja_riskrating__c);

        profile.rja_risklikelihood__c = 'Frequent';
        update profile;
        Assert.areEqual('Med/High', [SELECT rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id].rja_riskrating__c);

        profile.rja_riskimpact__c = 'High';
        update profile;
        Assert.areEqual('High', [SELECT rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id].rja_riskrating__c);
    }

    @IsTest
    static void unrelatedUpdateLeavesRatingAlone() {
        PartyProfile profile = RJA_TestDataFactory.buildProfile(accountId(), 'Low', 'Rare');
        insert profile;

        // Hand-edit the rating; renaming the record must not trigger a recalculation.
        profile.rja_riskrating__c = 'High';
        profile.Name = 'Renamed';
        update profile;
        Assert.areEqual('High', [SELECT rja_riskrating__c FROM PartyProfile WHERE Id = :profile.Id].rja_riskrating__c);
    }

    @IsTest
    static void bulkInsertIsRatedWithOneMatrixLoad() {
        Id acctId = accountId();
        List<PartyProfile> profiles = new List<PartyProfile>();
        for (Integer i = 0; i < 200; i++) {
            profiles.add(RJA_TestDataFactory.buildProfile(acctId, 'Medium', 'Frequent'));
        }
        Test.startTest();
        insert profiles;
        Test.stopTest();
        Assert.areEqual(200, [SELECT COUNT() FROM PartyProfile WHERE rja_riskrating__c = 'High']);
    }

    @IsTest
    static void inputsChangedDetectsEachField() {
        PartyProfile before = RJA_TestDataFactory.buildProfile(null, 'Low', 'Rare');
        PartyProfile impactChanged = RJA_TestDataFactory.buildProfile(null, 'High', 'Rare');
        PartyProfile likelihoodChanged = RJA_TestDataFactory.buildProfile(null, 'Low', 'Likely');
        Assert.isTrue(RJA_PartyProfileTriggerHandler.inputsChanged(before, null));
        Assert.isTrue(RJA_PartyProfileTriggerHandler.inputsChanged(impactChanged, before));
        Assert.isTrue(RJA_PartyProfileTriggerHandler.inputsChanged(likelihoodChanged, before));
        Assert.isFalse(RJA_PartyProfileTriggerHandler.inputsChanged(before.clone(), before));
    }
}
