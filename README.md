# Financial Risk Rating

Lets a risk team set a **Risk Likelihood** and **Risk Impact** for an Account and see the resulting **Risk Rating**, which is looked up in a Business Rules Engine decision matrix. The data is stored on the Account's **Party Profile**.

| | |
|---|---|
| Package | RJA Financial Risk Rating (unlocked 2GP, no namespace) |
| Package Id | `0HogK0000006s5lSAA` |
| Version | 1.0.0-1 — `04tgK000000mT4XQAU` (created with `--skip-validation`, see [Packaging status](#packaging-status)) |
| API version | 68.0 |

## How it works

```
User sets Likelihood + Impact (LWC or Flow)
        │  saves
        ▼
PartyProfile (rja_risklikelihood__c, rja_riskimpact__c)
        │  before insert / before update trigger
        ▼
RJA_RiskRatingService ──► decision matrix  rja_finriskratingmatrix
        │                   (falls back to a built-in copy if the matrix is missing)
        ▼
PartyProfile.rja_riskrating__c  ──► shown in the LWC / Flow
```

The rating is only recalculated when Impact or Likelihood is new or has changed.

## What is in the package

| Component | Type | Purpose |
|---|---|---|
| `rja_riskrating__c`, `rja_riskimpact__c`, `rja_risklikelihood__c` | Picklist fields on PartyProfile | Default `-`, history tracking on |
| `rja_airisksummary__c` | Long Text Area (131000) on PartyProfile | AI risk summary, history tracking on |
| `RJA_PartyProfileTrigger` | Apex trigger | Sets the rating before save |
| `RJA_PartyProfileTriggerHandler` | Apex class | Trigger logic (bulk safe, one matrix load per transaction) |
| `RJA_RiskRatingService` | Apex class | Matrix lookup with fall back |
| `RJA_RiskAssessmentController` | Apex class | Backs the LWC (get / save, runs in user mode) |
| `rjaRiskAssessment` | Lightning web component | Account record page component |
| `rja_setriskrating` | Screen flow ("Set Risk Rating") | Same capability as a flow, with reference tables |
| `Account.rja_Set_Risk_Rating` | Quick action | Launches the flow from an Account |
| `rja_labrjariskrating` | Permission set ("LabRJARiskRating") | Object, field, Apex and flow access |
| `RJA_Business_Account_Record_Page`, `Account` view override | Lightning page | Puts the component on Business Accounts |
| Test classes (`RJA_*Test`, `RJA_TestDataFactory`) | Apex | 100% coverage |

Not in the package (data, so it cannot be packaged): the decision matrix **rows** — loaded by `scripts/apex/loadFinRiskRatingMatrix.apex`.

## Dependencies

The package has no package dependencies, but the target org needs:

1. **Party Profile (`PartyProfile` object)** — part of Financial Services Cloud / the party data model. The package will not install without it.
2. **Business Rules Engine / Decision Matrices** — for the rating matrix. Without it the solution still works using the built-in copy of the matrix, but ratings can then only be changed in code.
3. **Lightning Experience** and Flow (screen flows).
4. Permission set licence for Party Profile for any user who is assigned the permission set (the same licence you already use for Party Profile).

## The rating matrix

Matrix `rja_finriskratingmatrix` — *Financial Risk Rating Matrix*. Columns: Impact (in), Likelihood (in), Rating (out).

| Impact \ Likelihood | Rare | Unlikely | Possible | Likely | Frequent |
|---|---|---|---|---|---|
| **Low** | Low | Low | Low/Med | Low/Med | Med/High |
| **Low/Med** | Low | Low | Low/Med | Med/High | Med/High |
| **Medium** | Low | Low/Med | Med/High | Med/High | High |
| **Med/High** | Low/Med | Low/Med | Med/High | High | High |
| **High** | Low/Med | Med/High | High | High | High |
| `-` / `-` | `-` | | | | |

Any other combination that includes `-` gives `-`. To change a rating, edit the row in **Setup > Decision Matrices**; no deployment is needed (the matrix is read once per transaction).

## Deploying

### Option A: install the package

```bash
sf package install --package 04tgK000000mT4XQAU --target-org <alias> --wait 20 --security-type AdminsOnly
```

### Option B: deploy the source

```bash
sf project deploy start --source-dir force-app --target-org <alias> --test-level RunLocalTests
```

### After either option

1. **Load the matrix rows** (once per org; safe to re-run):

   ```bash
   sf apex run --file scripts/apex/loadFinRiskRatingMatrix.apex --target-org <alias>
   ```

2. **Assign the permission set** to users who will set ratings:

   ```bash
   sf org assign permset --name rja_labrjariskrating --on-behalf-of <username> --target-org <alias>
   ```

3. **Page placement**: the package activates *Business Account Record Page* as the Account view page; the component only shows for the *Business_Account* record type. If your org already has its own Account page, open it in Lightning App Builder and drag **Risk Assessment** onto it instead.
4. *(Optional)* Add the **Set Risk Rating** quick action to the Account page layout / highlights panel.

## Using the components

### Risk Assessment (LWC)

Place on an Account record page. Pick a likelihood and impact, then select **Set Rating**. The values are saved to the Party Profile (created if the Account has none), the trigger sets the rating, and the component shows it with the heat map outlining the saved combination.

| Property | Default | Description |
|---|---|---|
| `showAiSummary` | `false` | Shows the *AI Risk Summary* from the Party Profile when switched on |

The component only shows the summary; populating `rja_airisksummary__c` is up to your own process (for example a prompt template or flow).

### Set Risk Rating (flow)

Screen flow for an Account (`recordId` is passed in). It finds the Account's Party Profile, or creates one named after the Account, then shows Risk Likelihood and Risk Impact side by side with the current Risk Rating (read only). Below are two reference tables describing each level; they are plain Display Text elements, so edit them in Flow Builder to change the wording. **Finish** saves likelihood and impact and the trigger updates the rating.

## Testing

```bash
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 20 --target-org <alias>
npm install
npm run test:unit:coverage
```

## Packaging status

Version `1.0.0-1` was built with `--skip-validation` because the Dev Hub cannot create a scratch org that contains the Party Profile object (it needs Financial Services Cloud, which is not available as a scratch org feature). Consequences:

- It installs into sandboxes and dev orgs, but **it cannot be promoted** to a released version.
- To release, create the version from a scratch org based on an org shape or snapshot of an FSC org, then run `sf package version create --code-coverage` and `sf package version promote`.
- Apex tests pass in the development sandbox with 100% coverage on every class.
