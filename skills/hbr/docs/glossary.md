# Glossary

Each term on this page has one meaning, and each concept has one term. Harbor
documentation, command output and web pages use these words for these
concepts.

Terms that name a Harbor resource are capitalized. `hbr` in code formatting is
the command; the product is Harbor.

## Code

| Term | Meaning |
|---|---|
| Repository | A Git repository that Harbor hosts, together with its Posts, Automations and configuration. |
| Mirror | A Repository that Harbor keeps as a read-only copy of a repository hosted elsewhere. |
| Sync target | Another Git server that Harbor pushes a Repository's refs to. |
| Branch post | A Post that tracks one branch from first push to merge. It does the work of a pull request. |
| adopt | Transfer a resource made by command to Configuration while keeping its ID. |
| Configuration | The `.hbr` files in a Repository that declare its Agents, Images, Environments, Automations, Sync targets and permissions. An apply request makes a committed candidate effective. |

## Compute

| Term | Meaning |
|---|---|
| Image | The starting state for an Environment: a container source, a checkout location and a setup script. |
| Image revision | One prepared, immutable build of an Image. A new Environment starts from the latest revision. |
| Environment configuration | The declaration of an Environment: its Image, Services, Endpoints and retention. |
| Environment | One running, writable place where a person, a command or an Agent works. Harbor starts it from an Environment configuration. |
| workspace | The checkout directory inside an Environment. It is a plain word, not a resource. |
| Service | A supporting process that runs beside an Environment, such as a database or a Docker daemon. |
| Endpoint | A network address that Harbor publishes for a port inside an Environment. |
| Secret | A named value that Harbor stores encrypted and supplies to a Run or a Sync target. Configuration refers to a Secret by name and never contains its value. |

## Automation

| Term | Meaning |
|---|---|
| Event | A record that something happened in a Repository, such as a push, a new Message or a finished Run. |
| Inbound source | A named HTTP endpoint in a Repository that accepts external Events from one Service account. |
| Automation | Configured work. It names an Action and, optionally, the Events that start it. |
| Trigger | The part of an Automation that names an Event type and the Conditions an Event must meet to start a Run. |
| Condition | A test on the fields of an Event. |
| Action | What an Automation does when it runs: a command, an Agent, a webhook, or a built-in operation. |
| Run | One execution of an Automation. It has a status, logs, a result and Artifacts. |
| Artifact | A file that Harbor stores and links to a Run or a Post. |
| Gate | A named, permissioned checkpoint on a subject, such as a commit or a Post, that records whether a requirement is pending, passed or failed. |

## Collaboration

| Term | Meaning |
|---|---|
| Post | A durable record of discussion or work in a Repository. |
| Kind | The broad type of a Post, such as `task` or `branch`. |
| Task | A Post of kind `task`: work that someone is asked to do. |
| Message | One entry in the conversation of a Post. |
| Anchor | The Git location that a Post applies to: a ref, a commit, a file or a line range. |
| Link | A typed relationship from one Post to another, such as `resolves`. |
| Tag | A label on a Post. |
| Assignment | The record that one Actor is responsible for a Post. |
| Mention | A handle written as `@name` in a Message. It notifies that Actor and creates an Event. |

## People and Agents

| Term | Meaning |
|---|---|
| User | A person with an account on a Harbor server. |
| Service account | An account for an external program. It signs in with an access token. |
| Agent | Configuration for AI work in a Repository: a backend, a model and instructions. Every Agent has an Identity, so it can be assigned, mentioned and granted permissions. |
| Backend | The program on the server host that runs an Agent's model: `codex` for OpenAI models or `claude` for Claude models. |
| Identity | Who is acting: a User, a Service account or an Agent. A handle is the name of an Identity. |
| Scope | The piece of work an Identity is acting on, such as one Post, one Run or one Environment. |
| Actor | An Identity acting in a Scope. Harbor checks permissions for, and attributes every action to, an Actor. |
| Operator | Whoever has shell access to the server host. The Operator is not a User and does not sign in. |
| Group | A named set of Identities that can receive a Grant. |

## Permissions

| Term | Meaning |
|---|---|
| permission | What an Actor is allowed to do. It is a plain word. |
| Policy | A named set of permissions. |
| Grant | The assignment of a Policy to an Identity, a Group or a Repository. A User recipient can name one Environment Scope. |
| Grant request | A Grant in the requested state. It allows nothing until approved. A refusal requests permission for the refused Agent, User or Repository identity, including a User in one exact Environment. Approval permits its retry within existing limits. Requests have no default expiry. |
| Repository grant | The Grant that a Repository holds. It is the upper limit of what any Automation in that Repository can be granted. |
| Approval | An Actor's decision to let held work execute or a proposed Configuration change take effect. |
