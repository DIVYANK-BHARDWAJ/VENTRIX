## Summary

Describe what changed and why.

## Change Type

- [ ] UI / UX
- [ ] Product behavior
- [ ] Database / migration
- [ ] Authentication / authorization
- [ ] Security
- [ ] Round 1 simulation
- [ ] Round 2 judging
- [ ] Round 3 market / settlement
- [ ] Scoring / qualification / awards
- [ ] Realtime / resilience
- [ ] Operations / deployment
- [ ] Documentation

## Risk Classification

- [ ] Low
- [ ] Medium
- [ ] High
- [ ] Critical

Explain the classification:

## Invariants

Which invariants must remain true after this change?

- 
- 

## Verification

- [ ] `npm run format:check`
- [ ] `npm run lint`
- [ ] `npm run typecheck`
- [ ] `npm run test:run`
- [ ] `npm run build`
- [ ] Relevant SQL/database verification
- [ ] Relevant Playwright/E2E flow
- [ ] Manual verification where appropriate

Evidence / commands / results:

## Database & Migration Impact

Does this change add or alter migrations, RLS, functions, triggers, constraints, or generated DB types?

## Security & Authorization Impact

Does this change alter trust boundaries, role visibility, privileged actions, secret handling, or sensitive data?

## Competition Integrity Impact

Does this affect scoring, qualification, timing, hidden information, judge isolation, market behavior, or final results?

## Rollback

How can this change be safely rolled back? Is rollback safe during a live event?

## Documentation

- [ ] README/docs updated where necessary
- [ ] CHANGELOG updated when notable
- [ ] No documentation changes required

## Screenshots / Recordings

For visual changes, add before/after evidence where useful.

## Final Checklist

- [ ] I did not commit secrets or private event data.
- [ ] I did not weaken RLS/RPC authorization to make the feature work.
- [ ] I understand the code I am submitting, including AI-assisted code.
- [ ] I added or updated tests for behavior changes.
- [ ] I documented rule or invariant changes explicitly.
