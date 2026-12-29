/**
 * Apex controller for the rjaRiskAssessment Lightning web component.
 *
 * The component lives on an Account. The risk data lives on the Account's
 * PartyProfile, so this class finds (or creates) that profile and saves
 * changes to it. The Risk Rating itself is never set here - saving the profile
 * fires RJA_PartyProfileTrigger, which looks the rating up in the decision
 * matrix. We simply re-read the record afterwards.
 */
public with sharing class RJA_RiskAssessmentController {

    // Lets a unit test force the DML error path, which is hard to trigger with valid data.
    @TestVisible
    private static Boolean simulateSaveFailure = false;

    /** Payload returned to the LWC. */
    public class Assessment {
        @AuraEnabled public Id partyProfileId;
        @AuraEnabled public String impact;
        @AuraEnabled public String likelihood;
        @AuraEnabled public String rating;
        @AuraEnabled public String aiSummary;
    }

    /** Current assessment for the account. Cacheable so the component can use @wire and refreshApex. */
    @AuraEnabled(cacheable=true)
    public static Assessment getAssessment(Id accountId) {
        return toAssessment(findProfile(accountId));
    }

    /** Heat map data (from the decision matrix). */
    @AuraEnabled(cacheable=true)
    public static List<RJA_RiskRatingService.MatrixEntry> getRatingMatrix() {
        return RJA_RiskRatingService.getMatrixEntries();
    }

    /**
     * Saves likelihood and impact to the account's PartyProfile, creating it if needed,
     * and returns the refreshed assessment including the rating set by the trigger.
     */
    @AuraEnabled
    public static Assessment saveAssessment(Id accountId, String likelihood, String impact) {
        validate(likelihood, RJA_RiskRatingService.LIKELIHOODS);
        validate(impact, RJA_RiskRatingService.IMPACTS);

        PartyProfile profile = findProfile(accountId);
        if (profile == null) {
            profile = new PartyProfile(AccountId = accountId, Name = accountName(accountId));
        }
        profile.rja_risklikelihood__c = likelihood;
        profile.rja_riskimpact__c = impact;

        try {
            if (simulateSaveFailure) {
                throw new DmlException('Simulated save failure');
            }
            // User mode so object and field security are enforced for the running user.
            Database.upsert(profile, AccessLevel.USER_MODE);
        } catch (DmlException e) {
            throw auraError(e.getMessage());
        }

        // Re-read: the trigger has populated the rating.
        return toAssessment(findProfile(accountId));
    }

    // ---------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------

    /** AuraHandledException only shows its text to the client (and in tests) if the message is set explicitly. */
    private static AuraHandledException auraError(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    private static PartyProfile findProfile(Id accountId) {
        List<PartyProfile> profiles = [
            SELECT Id, rja_riskimpact__c, rja_risklikelihood__c, rja_riskrating__c, rja_airisksummary__c
            FROM PartyProfile
            WHERE AccountId = :accountId
            WITH USER_MODE
            ORDER BY CreatedDate ASC
            LIMIT 1
        ];
        return profiles.isEmpty() ? null : profiles[0];
    }

    private static String accountName(Id accountId) {
        List<Account> accounts = [SELECT Name FROM Account WHERE Id = :accountId WITH USER_MODE LIMIT 1];
        if (accounts.isEmpty()) {
            throw auraError('Account not found or you do not have access to it.');
        }
        return accounts[0].Name;
    }

    /** Only accept values that exist in the matrix (a blank/"-" means "not yet assessed"). */
    private static void validate(String value, List<String> allowed) {
        if (String.isBlank(value) || value == RJA_RiskRatingService.NONE) {
            return;
        }
        if (!allowed.contains(value)) {
            throw auraError('Invalid value: ' + value);
        }
    }

    private static Assessment toAssessment(PartyProfile profile) {
        Assessment result = new Assessment();
        // No profile yet: report the neutral defaults so the LWC can render.
        result.impact = profile == null ? RJA_RiskRatingService.NONE : profile.rja_riskimpact__c;
        result.likelihood = profile == null ? RJA_RiskRatingService.NONE : profile.rja_risklikelihood__c;
        result.rating = profile == null ? RJA_RiskRatingService.NONE : profile.rja_riskrating__c;
        if (profile != null) {
            result.partyProfileId = profile.Id;
            result.aiSummary = profile.rja_airisksummary__c;
        }
        return result;
    }
}
