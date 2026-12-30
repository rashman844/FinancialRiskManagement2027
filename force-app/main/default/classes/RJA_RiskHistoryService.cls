/**
 * Reads Party Profile field history for the risk fields so the LWC can show
 * "who changed what, and when" and offer to put the old values back.
 *
 * One save writes one history row per changed field, all with the same user and
 * timestamp. "The last change" is therefore every tracked row that shares the
 * newest timestamp and user.
 */
public with sharing class RJA_RiskHistoryService {

    /** Tracked fields we report on, in display order. */
    private static final List<String> FIELDS = new List<String>{
        'rja_risklikelihood__c', 'rja_riskimpact__c', 'rja_riskrating__c'
    };
    private static final Map<String, String> LABELS = new Map<String, String>{
        'rja_risklikelihood__c' => 'Risk Likelihood',
        'rja_riskimpact__c' => 'Risk Impact',
        'rja_riskrating__c' => 'Risk Rating'
    };

    // History rows cannot be written by tests, so they inject them here. Rows are plain maps
    // (the same shape as JSON-serialised PartyProfileHistory records).
    @TestVisible
    private static List<Map<String, Object>> mockHistory;

    public class ChangeItem {
        @AuraEnabled public String field;
        @AuraEnabled public String label;
        @AuraEnabled public String oldValue;
        @AuraEnabled public String newValue;
    }

    public class ChangeSet {
        @AuraEnabled public String changedBy;
        @AuraEnabled public Datetime changedAt;
        @AuraEnabled public List<ChangeItem> items = new List<ChangeItem>();
    }

    /**
     * The most recent change to likelihood, impact or rating, or null if there is none.
     */
    public static ChangeSet getLastChange(Id partyProfileId) {
        List<Map<String, Object>> rows = mockHistory != null ? mockHistory : queryHistory(partyProfileId);
        if (rows.isEmpty()) {
            return null;
        }

        // Rows arrive newest first, so the first row defines "the last save".
        Map<String, Object> newest = rows[0];
        Map<String, ChangeItem> byField = new Map<String, ChangeItem>();
        for (Map<String, Object> row : rows) {
            String field = (String) row.get('Field');
            if (row.get('CreatedDate') == newest.get('CreatedDate') && row.get('CreatedById') == newest.get('CreatedById') && !byField.containsKey(field)) {
                ChangeItem item = new ChangeItem();
                item.field = field;
                item.label = LABELS.get(field);
                item.oldValue = valueOf(row.get('OldValue'));
                item.newValue = valueOf(row.get('NewValue'));
                byField.put(field, item);
            }
        }

        ChangeSet result = new ChangeSet();
        result.changedAt = (Datetime) JSON.deserialize('"' + newest.get('CreatedDate') + '"', Datetime.class);
        Map<String, Object> createdBy = (Map<String, Object>) newest.get('CreatedBy');
        result.changedBy = createdBy == null ? null : (String) createdBy.get('Name');
        for (String field : FIELDS) {
            if (byField.containsKey(field)) {
                result.items.add(byField.get(field));
            }
        }
        return result;
    }

    /**
     * Puts the old values from a change back onto the profile (in memory; the caller saves).
     * Empty old values become "-", the picklist default.
     */
    public static void applyOldValues(PartyProfile profile, ChangeSet change) {
        for (ChangeItem item : change.items) {
            profile.put(item.field, String.isBlank(item.oldValue) ? RJA_RiskRatingService.NONE : item.oldValue);
        }
    }

    /**
     * Newest first. The records are converted to maps so real and test data share one code path.
     */
    private static List<Map<String, Object>> queryHistory(Id partyProfileId) {
        List<PartyProfileHistory> rows = [
            SELECT Field, OldValue, NewValue, CreatedDate, CreatedById, CreatedBy.Name
            FROM PartyProfileHistory
            WHERE PartyProfileId = :partyProfileId AND Field IN :FIELDS
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 20
        ];
        List<Map<String, Object>> result = new List<Map<String, Object>>();
        for (Object raw : (List<Object>) JSON.deserializeUntyped(JSON.serialize(rows))) {
            result.add((Map<String, Object>) raw);
        }
        return result;
    }

    private static String valueOf(Object value) {
        return value == null ? null : String.valueOf(value);
    }
}
