/**
 * Handler for RJA_PartyProfileTrigger.
 *
 * Keeps rja_riskrating__c in step with Risk Impact and Risk Likelihood. The
 * rating is only recalculated when one of the two inputs is new or has changed,
 * so a manual edit to any other field never touches the rating.
 */
public with sharing class RJA_PartyProfileTriggerHandler {

    /**
     * Before insert / before update entry point.
     *
     * @param newRecords records being saved (Trigger.new)
     * @param oldRecords previous versions keyed by Id; null on insert
     */
    public static void setRiskRatings(List<PartyProfile> newRecords, Map<Id, SObject> oldRecords) {
        List<PartyProfile> toRate = new List<PartyProfile>();

        for (PartyProfile profile : newRecords) {
            PartyProfile previous = oldRecords == null ? null : (PartyProfile) oldRecords.get(profile.Id);
            if (inputsChanged(profile, previous)) {
                toRate.add(profile);
            }
        }

        // One matrix lookup for the whole batch - no queries inside the loop above.
        if (!toRate.isEmpty()) {
            RJA_RiskRatingService.applyRatings(toRate);
        }
    }

    /**
     * An insert always counts as a change. On update we compare impact and likelihood only.
     */
    @TestVisible
    private static Boolean inputsChanged(PartyProfile current, PartyProfile previous) {
        if (previous == null) {
            return true;
        }
        return current.rja_riskimpact__c != previous.rja_riskimpact__c
            || current.rja_risklikelihood__c != previous.rja_risklikelihood__c;
    }
}
