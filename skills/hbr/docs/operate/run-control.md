# Repository Run retry and cancellation

A Run is one execution of an Automation. Retrying or canceling a Run is an
ordinary Repository workflow, authorized independently from viewing and host
administration. An Operator assigns the shared maintainer role to a
Repository-scoped Group; account administrator status grants no bypass. See
[Repository roles](repository-roles.md) for account enrollment and upgrading
installed role Policies and Grants.

| Action | Required current permissions (scoped tokens also need matching limits) | API |
| --- | --- | --- |
| Retry | `run.read` and `run.retry` in the owning Repository | `POST /api/v1/runs/<run>/retry` |
| Cancel | `run.read` and `run.cancel` in the owning Repository | `POST /api/v1/runs/<run>/cancel` |

Both operations apply to a whole Repository, including future Runs. They cannot
target one specific Run, ref or another Repository. Listing and logs remain
independent `run.list` and `run.logs` permissions; control does not require
them. A reader cannot control Runs. Harbor checks authentication, credential
validity and live Group or Grant permissions when accepting the request and
again before committing the change or finalizing a cancellation.

```sh
hbr runs retry run-12345678
hbr runs cancel run-12345678
```

The CLI returns the resulting Run ID and status. The browser Run detail page
shows **Cancel Run** for queued or running Runs and **Retry Run** for failed,
dead, interrupted or canceled Runs when the caller holds the required
permissions. Browser actions post to `POST /<repository>/runs/<run>/retry` and
`POST /<repository>/runs/<run>/cancel`, then redirect to the resulting Run.
Session mutations enforce same-origin protection. Harbor checks every request
against current lifecycle state and permissions; hiding a button is not
authorization.

Retry preserves the original Run snapshot, execution Actor, provenance, subject
snapshot, delivery stream, evaluation rules and queue constraints. Current
execution permissions must still permit that pinned work. Retry does not switch
the execution Actor to the maintainer or load newer Automation Configuration.
Missing provenance and competing evaluations still block retry. Cancellation
stops queued or running work, moves the Run to its terminal state and releases
its concurrency slots. Invalid lifecycle transitions fail.

Live CLI sessions use current account and Group permissions. Scoped personal,
Service account and capability tokens retain their saved limits: replace an
insufficient token with the **Retry and cancel Runs** (`run-control`) preset in
Account settings. This preset includes `run.read`, without adding `run.list` or
`run.logs`. Issuing a Service account token still requires the issuer's
independent delegation permissions; Repository maintainer membership does not
grant credential administration.

Run retry and cancellation are unavailable inside a Run. Host administration
uses the private same-OS-user Operator socket. Installation never runs automatic
retries, cancellations or permission upgrades.
