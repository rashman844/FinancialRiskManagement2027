import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getAssessment from '@salesforce/apex/RJA_RiskAssessmentController.getAssessment';
import getRatingMatrix from '@salesforce/apex/RJA_RiskAssessmentController.getRatingMatrix';
import saveAssessment from '@salesforce/apex/RJA_RiskAssessmentController.saveAssessment';
import { IMPACTS, LIKELIHOODS, NONE, toLookup, toneOf, toOptions } from './riskModel';

/**
 * Risk assessment for an Account.
 * Reads and writes the Account's Party Profile. The Risk Rating is never calculated
 * here for saving: Apex saves likelihood and impact, the PartyProfile trigger asks the
 * decision matrix for the rating, and we show what comes back.
 */
export default class RjaRiskAssessment extends LightningElement {
    @api recordId;
    /** Set in App Builder. The AI summary is hidden unless this is switched on. */
    @api showAiSummary = false;

    likelihoodOptions = toOptions([...LIKELIHOODS].reverse());
    impactOptions = toOptions(IMPACTS);
    impactColumns = IMPACTS;

    assessment = { likelihood: NONE, impact: NONE, rating: NONE };
    matrix = {};
    draftLikelihood;
    draftImpact;
    isLoading = true;
    isSaving = false;
    errorMessage = '';
    statusMessage = '';

    wiredAssessment;

    @wire(getAssessment, { accountId: '$recordId' })
    wiredAssessmentResult(result) {
        this.wiredAssessment = result;
        const { data, error } = result;
        if (data) {
            this.assessment = data;
            this.errorMessage = '';
            this.isLoading = false;
        } else if (error) {
            this.errorMessage = this.reduceError(error);
            this.isLoading = false;
        }
    }

    @wire(getRatingMatrix)
    wiredMatrix({ data, error }) {
        if (data) {
            this.matrix = toLookup(data);
        } else if (error) {
            this.errorMessage = this.reduceError(error);
        }
    }

    // ---- values shown in the form ----------------------------------------

    get likelihoodValue() {
        return this.draftLikelihood ?? this.assessment.likelihood ?? NONE;
    }

    get impactValue() {
        return this.draftImpact ?? this.assessment.impact ?? NONE;
    }

    get hasChanges() {
        return this.likelihoodValue !== (this.assessment.likelihood ?? NONE) || this.impactValue !== (this.assessment.impact ?? NONE);
    }

    get setRatingDisabled() {
        return String(!this.hasChanges || this.isSaving);
    }

    get saveLabel() {
        return this.isSaving ? 'Saving…' : 'Set Rating';
    }

    // ---- rating ------------------------------------------------------------

    get rating() {
        return this.assessment.rating || NONE;
    }

    get ratingClass() {
        return `rating tone-${toneOf(this.rating)}`;
    }

    get summaryText() {
        return this.assessment.aiSummary;
    }

    get shouldShowSummary() {
        return this.showAiSummary === true && Boolean(this.summaryText);
    }

    get hasError() {
        return Boolean(this.errorMessage);
    }

    // ---- heat map -----------------------------------------------------------

    get legend() {
        return IMPACTS.map((label) => ({ label, swatch: `swatch tone-${toneOf(label)}` }));
    }

    get rows() {
        const savedLikelihood = this.assessment.likelihood;
        const savedImpact = this.assessment.impact;
        return [...LIKELIHOODS].reverse().map((likelihood, index) => ({
            likelihood,
            first: index === 0,
            cells: IMPACTS.map((impact) => {
                const rating = this.matrix[`${impact}|${likelihood}`] ?? NONE;
                const active = likelihood === savedLikelihood && impact === savedImpact;
                return {
                    impact,
                    rating,
                    active,
                    className: `cell tone-${toneOf(rating)}${active ? ' active' : ''}`
                };
            })
        }));
    }

    // ---- handlers -----------------------------------------------------------

    handleLikelihoodChange(event) {
        this.draftLikelihood = event.detail.value;
        this.statusMessage = '';
    }

    handleImpactChange(event) {
        this.draftImpact = event.detail.value;
        this.statusMessage = '';
    }

    async handleSetRating() {
        if (!this.hasChanges || this.isSaving) {
            return;
        }
        this.isSaving = true;
        this.errorMessage = '';
        try {
            this.assessment = await saveAssessment({
                accountId: this.recordId,
                likelihood: this.likelihoodValue,
                impact: this.impactValue
            });
            this.draftLikelihood = undefined;
            this.draftImpact = undefined;
            this.statusMessage = `Rating set to ${this.rating}.`;
            this.dispatchEvent(new ShowToastEvent({ title: 'Risk rating updated', message: this.statusMessage, variant: 'success' }));
            // The wire serves cached data; refresh so other components on the page see the change too.
            await refreshApex(this.wiredAssessment);
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.isSaving = false;
        }
    }

    reduceError(error) {
        const body = error?.body;
        if (Array.isArray(body)) {
            return body.map((e) => e.message).join(', ');
        }
        return body?.message || error?.message || 'Unknown error';
    }
}
