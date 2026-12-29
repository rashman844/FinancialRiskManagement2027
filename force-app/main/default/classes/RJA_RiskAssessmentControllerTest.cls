/**
 * Tests for RJA_RiskAssessmentController, run as a user who only has the
 * LabRJARiskRating permission set so field security is exercised too.
 */
@IsTest
private class RJA_RiskAssessmentControllerTest {

    @TestSetup
    static void setup() {
        RJA_TestDataFactory.createAccount();
        RJA_TestDataFactory.createRatingUser(true);
    }

    private static User ratingUser() {
        return [SELECT Id FROM User WHERE LastName = 'RiskTester' LIMIT 1];
    }

    private static Id accountId() {
        return [SELECT Id FROM Account LIMIT 1].Id;
    }

    @IsTest
    static void noProfileReturnsNeutralValues() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            RJA_RiskAssessmentController.Assessment result = RJA_RiskAssessmentController.getAssessment(acctId);
            Assert.isNull(result.partyProfileId);
            Assert.areEqual('-', result.impact);
            Assert.areEqual('-', result.likelihood);
            Assert.areEqual('-', result.rating);
        }
    }

    @IsTest
    static void saveCreatesProfileAndReturnsTriggerRating() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            RJA_RiskAssessmentController.Assessment result = RJA_RiskAssessmentController.saveAssessment(acctId, 'Likely', 'Med/High');
            Assert.isNotNull(result.partyProfileId);
            Assert.areEqual('Likely', result.likelihood);
            Assert.areEqual('Med/High', result.impact);
            Assert.areEqual('High', result.rating);

            // Profile is named after the account.
            Assert.areEqual('Risk Test Account', [SELECT Name FROM PartyProfile WHERE Id = :result.partyProfileId].Name);
        }
    }

    @IsTest
    static void saveUpdatesExistingProfile() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            Id firstId = RJA_RiskAssessmentController.saveAssessment(acctId, 'Rare', 'Low').partyProfileId;
            RJA_RiskAssessmentController.Assessment second = RJA_RiskAssessmentController.saveAssessment(acctId, 'Frequent', 'High');
            Assert.areEqual(firstId, second.partyProfileId, 'Same profile reused');
            Assert.areEqual('High', second.rating);
            Assert.areEqual(1, [SELECT COUNT() FROM PartyProfile WHERE AccountId = :acctId]);
            Assert.areEqual('High', RJA_RiskAssessmentController.getAssessment(acctId).rating);
        }
    }

    @IsTest
    static void aiSummaryIsReturned() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            Id profileId = RJA_RiskAssessmentController.saveAssessment(acctId, 'Rare', 'Low').partyProfileId;
            update new PartyProfile(Id = profileId, rja_airisksummary__c = 'Summary text');
            Assert.areEqual('Summary text', RJA_RiskAssessmentController.getAssessment(acctId).aiSummary);
        }
    }

    @IsTest
    static void blankOrDashValuesAreAccepted() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            RJA_RiskAssessmentController.Assessment result = RJA_RiskAssessmentController.saveAssessment(acctId, '-', null);
            Assert.areEqual('-', result.rating);
        }
    }

    @IsTest
    static void invalidValuesAreRejected() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            try {
                RJA_RiskAssessmentController.saveAssessment(acctId, 'Sometimes', 'Low');
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Invalid value'));
            }
        }
    }

    @IsTest
    static void missingAccountIsRejected() {
        // A well-formed Account Id that does not exist.
        Id missing = Id.valueOf(Account.SObjectType.getDescribe().getKeyPrefix() + '000000000000');
        System.runAs(ratingUser()) {
            try {
                RJA_RiskAssessmentController.saveAssessment(missing, 'Rare', 'Low');
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Account not found'));
            }
        }
    }

    @IsTest
    static void userWithoutPermissionSetCannotSave() {
        User noAccess = RJA_TestDataFactory.createRatingUser(false);
        Id acctId = accountId();
        Boolean blocked = false;
        System.runAs(noAccess) {
            try {
                RJA_RiskAssessmentController.saveAssessment(acctId, 'Rare', 'Low');
            } catch (Exception e) {
                blocked = true;
            }
        }
        Assert.isTrue(blocked, 'Field/object security must be enforced');
    }

    @IsTest
    static void saveFailureIsReportedAsAuraError() {
        Id acctId = accountId();
        System.runAs(ratingUser()) {
            RJA_RiskAssessmentController.simulateSaveFailure = true;
            try {
                RJA_RiskAssessmentController.saveAssessment(acctId, 'Rare', 'Low');
                Assert.fail('Expected an AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Simulated save failure'));
            }
        }
    }

    @IsTest
    static void ratingMatrixHas25Entries() {
        System.runAs(ratingUser()) {
            Assert.areEqual(25, RJA_RiskAssessmentController.getRatingMatrix().size());
        }
    }
}
