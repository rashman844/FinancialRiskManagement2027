import { createElement } from 'lwc';
import { registerApexTestWireAdapter } from '@salesforce/sfdx-lwc-jest';

import { refreshApex } from '@salesforce/apex';
import RjaRiskAssessment from 'c/rjaRiskAssessment';
import getAssessment from '@salesforce/apex/RJA_RiskAssessmentController.getAssessment';
import getRatingMatrix from '@salesforce/apex/RJA_RiskAssessmentController.getRatingMatrix';
import saveAssessment from '@salesforce/apex/RJA_RiskAssessmentController.saveAssessment';

const assessmentAdapter = registerApexTestWireAdapter(getAssessment);
const matrixAdapter = registerApexTestWireAdapter(getRatingMatrix);

jest.mock('@salesforce/apex/RJA_RiskAssessmentController.saveAssessment', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });

const IMPACTS = ['Low', 'Low/Med', 'Medium', 'Med/High', 'High'];
const LIKELIHOODS = ['Rare', 'Unlikely', 'Possible', 'Likely', 'Frequent'];
// Same grid as the Apex default table: rows = impact, columns = Rare..Frequent.
const GRID = [
    ['Low', 'Low', 'Low/Med', 'Low/Med', 'Med/High'],
    ['Low', 'Low', 'Low/Med', 'Med/High', 'Med/High'],
    ['Low', 'Low/Med', 'Med/High', 'Med/High', 'High'],
    ['Low/Med', 'Low/Med', 'Med/High', 'High', 'High'],
    ['Low/Med', 'Med/High', 'High', 'High', 'High']
];
const MATRIX = IMPACTS.flatMap((impact, i) => LIKELIHOODS.map((likelihood, j) => ({ impact, likelihood, rating: GRID[i][j] })));

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function mount(props = {}) {
    const element = createElement('c-rja-risk-assessment', { is: RjaRiskAssessment });
    element.recordId = '001000000000001AAA';
    Object.assign(element, props);
    document.body.appendChild(element);
    return element;
}

const combos = (el) => el.shadowRoot.querySelectorAll('lightning-combobox');
const saveButton = (el) => el.shadowRoot.querySelector('button.set-rating');
const change = (combobox, value) => combobox.dispatchEvent(new CustomEvent('change', { detail: { value } }));

describe('c-rja-risk-assessment', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the saved values and rating from the Party Profile', async () => {
        const el = mount();
        matrixAdapter.emit(MATRIX);
        assessmentAdapter.emit({ partyProfileId: 'a00', likelihood: 'Likely', impact: 'Med/High', rating: 'High' });
        await flushPromises();

        const [likelihood, impact] = combos(el);
        expect(likelihood.value).toBe('Likely');
        expect(impact.value).toBe('Med/High');
        expect(el.shadowRoot.querySelector('.rating strong').textContent).toBe('High');
        expect(el.shadowRoot.querySelector('.rating').classList).toContain('tone-high');
    });

    it('offers the picklist values, with "-" first', async () => {
        const el = mount();
        assessmentAdapter.emit({ likelihood: '-', impact: '-', rating: '-' });
        await flushPromises();

        const [likelihood, impact] = combos(el);
        expect(likelihood.options.map((o) => o.value)).toEqual(['-', 'Frequent', 'Likely', 'Possible', 'Unlikely', 'Rare']);
        expect(impact.options.map((o) => o.value)).toEqual(['-', 'Low', 'Low/Med', 'Medium', 'Med/High', 'High']);
        expect(el.shadowRoot.querySelector('.rating').classList).toContain('tone-none');
    });

    it('draws the heat map from the decision matrix and outlines the saved cell', async () => {
        const el = mount();
        matrixAdapter.emit(MATRIX);
        assessmentAdapter.emit({ likelihood: 'Frequent', impact: 'Low', rating: 'Med/High' });
        await flushPromises();

        expect(el.shadowRoot.querySelectorAll('tbody tr').length).toBe(5);
        expect(el.shadowRoot.querySelectorAll('td.cell').length).toBe(25);
        const active = el.shadowRoot.querySelectorAll('td.cell.active');
        expect(active.length).toBe(1);
        expect(active[0].textContent).toContain('Med/High');
        // Frequent is the top row.
        expect(el.shadowRoot.querySelector('tbody tr .row-label').textContent).toBe('Frequent');
    });

    it('keeps Set Rating disabled until something changes', async () => {
        const el = mount();
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low' });
        await flushPromises();
        expect(saveButton(el).getAttribute('aria-disabled')).toBe('true');

        change(combos(el)[0], 'Likely');
        await flushPromises();
        expect(saveButton(el).getAttribute('aria-disabled')).toBe('false');

        // Changing back to the saved value clears the pending change.
        change(combos(el)[0], 'Rare');
        await flushPromises();
        expect(saveButton(el).getAttribute('aria-disabled')).toBe('true');

        saveButton(el).click();
        expect(saveAssessment).not.toHaveBeenCalled();
    });

    it('saves likelihood and impact and shows the rating returned by Apex', async () => {
        saveAssessment.mockResolvedValue({ partyProfileId: 'a00', likelihood: 'Likely', impact: 'High', rating: 'High' });
        const el = mount();
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low' });
        await flushPromises();
        const toasts = [];
        el.addEventListener('lightning__showtoast', (e) => toasts.push(e.detail));

        change(combos(el)[0], 'Likely');
        change(combos(el)[1], 'High');
        await flushPromises();
        saveButton(el).click();
        await flushPromises();

        expect(saveAssessment).toHaveBeenCalledWith({ accountId: '001000000000001AAA', likelihood: 'Likely', impact: 'High' });
        expect(refreshApex).toHaveBeenCalled();
        expect(el.shadowRoot.querySelector('.rating strong').textContent).toBe('High');
        expect(toasts[0].variant).toBe('success');
        expect(saveButton(el).getAttribute('aria-disabled')).toBe('true');
    });

    it('shows an error when the save fails', async () => {
        saveAssessment.mockRejectedValue({ body: { message: 'Insufficient access' } });
        const el = mount();
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low' });
        await flushPromises();

        change(combos(el)[1], 'High');
        await flushPromises();
        saveButton(el).click();
        await flushPromises();

        expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe('Insufficient access');
        // Draft is kept so the user can retry.
        expect(combos(el)[1].value).toBe('High');
    });

    it('formats array and plain errors from the wire', async () => {
        const el = mount();
        assessmentAdapter.error([{ message: 'First' }, { message: 'Second' }]);
        await flushPromises();
        expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe('First, Second');

        matrixAdapter.error({ message: 'Plain failure' });
        await flushPromises();
        expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe('Plain failure');
    });

    it('shows the platform default message when the error has no details', async () => {
        const el = mount();
        assessmentAdapter.error();
        await flushPromises();
        expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe('An internal server error has occurred');
    });

    it('hides the AI summary by default, even when one exists', async () => {
        const el = mount();
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low', aiSummary: 'Secret summary' });
        await flushPromises();
        expect(el.shadowRoot.querySelector('.summary')).toBeNull();
    });

    it('shows the AI summary when showAiSummary is on', async () => {
        const el = mount({ showAiSummary: true });
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low', aiSummary: 'Visible summary' });
        await flushPromises();
        expect(el.shadowRoot.querySelector('.summary-text').textContent).toBe('Visible summary');
    });

    it('shows nothing when the AI summary is on but empty', async () => {
        const el = mount({ showAiSummary: true });
        assessmentAdapter.emit({ likelihood: 'Rare', impact: 'Low', rating: 'Low' });
        await flushPromises();
        expect(el.shadowRoot.querySelector('.summary')).toBeNull();
    });
});
