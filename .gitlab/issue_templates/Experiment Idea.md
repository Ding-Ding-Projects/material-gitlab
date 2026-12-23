<!-- 
This template is for Growth experiments run through the Experimenator; Growth triages these ideas and runs the ones we take on. Ideas from any team are welcome.
-->

<!--
Before filling this in, check your idea fits.

IN SCOPE
- An A/B test on a GitLab.com product surface.
- Randomizable per user or per namespace, behind a GLEX experiment feature flag.

NOT IN SCOPE HERE
- Marketing-site tests on about.gitlab.com. These go to the Digital Experience Optimization
  program in Optimizely:
  https://handbook.gitlab.com/handbook/marketing/digital-experience/optimizely/
- Prompt or output quality evaluations, spikes, proposals and design docs. These are worth
  doing, they just are not A/B tests and the Experimenator cannot run them.
- Experiments your own group intends to build and run itself. See the Experiment Guide:
  https://docs.gitlab.com/development/experiment_guide/
- A change you are already confident in. Ship it rather than testing it.

Name the metric you expect to move, and say whether the event that measures it fires today.
"Not sure" is a useful answer; it tells us whether instrumentation work comes first.
-->

<!-- Keep it short: plain sentences, no filler. A reader should get the whole idea in under two minutes. Example: gitlab-org&24628 -->

## Experiment summary

We believe that if {change}, then we will see an increase in {primary metric}.

To verify that, we will {what the Variant does}, against {what Control sees today}.

And we'll measure the impact on {primary metric}, then on {secondary metrics}.

## Current state

<!-- 2–4 bullets: what users see today, where, and what's missing. Prior work as references only, one line each. -->

-

## Hypothesis

If {change}, then we will see an increase in {primary metric}, because {one-line reason}.

## Business problem

<!-- One sentence on the problem. One sentence on how it feeds Web Direct first orders. -->

## Supporting data

<!-- Every figure links to its source (sheet row, query or issue). If a figure hasn't been checked, say so in Known assumptions. -->

-

## Expected outcome

| Metric | Increase or Decrease |
|--------|----------------------|
| {Primary metric} (primary) | Increase |
| {Secondary metric} | Increase |
| Web Direct first orders within 45 days (also a guardrail) | Increase, and must not decrease |
| Guardrail: {what must not get worse} | No decrease |

## Experiment UX

<!-- Link the designs or prototype. -->

**Control:** {today's experience, one line}

**Variant:** {the change, 1–2 bullets}

| Control | Variant |
|---------|---------|
| {screenshot} | {screenshot} |

## Experiment implementation

**Setup:** {who is in the test, the split, the actor (user or namespace), and when they're assigned}
<!-- One line here. Full detail goes in the implementation issue. -->

**Run time:** sequential checks once a week on a fixed day, for up to {N} weeks. {One line on anything slow to read, e.g. first orders read at 45 days.}

**Go / no-go**

We check results once a week for up to {N} weeks, and guardrails every day.

- **Ship** if {primary metric} goes up in the Variant and no guardrail is hit.
- **Stop** if the Variant does worse, or there's no clear win after {N} weeks. Turn the flag off and note what we learned.
- **Pause right away** if a guardrail is hit:
  - errors on {page} go up by more than [X]
  - the 50/50 split is off by more than [X] (a setup problem, not a result)
- **Check first orders after shipping.** First orders take about 45 days to read, so we look again at 45 days and roll back if they're down by more than [X].

The [X] limits and what counts as a clear win are set with Data before launch.

**Sequencing:** {other experiments on the same page or moment, and the order or holdout. "None known" if none.}

## Known assumptions

<!-- Up to 3 bullets: what we're assuming, and what would change the plan if it's wrong. -->

-

## Results, lessons learned, next steps

To be filled in after the test.

/label ~"workflow::validation backlog" ~"experiment idea" ~"epic-status-update" ~"section::growth"
