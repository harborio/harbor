# Overview

Harbor is one place to run the whole life of a software project. This page
explains how its parts fit together. Each part has its own guide.

## Three primitives

**Code.** Harbor hosts Git Repositories. You push and pull with ordinary Git.
See [Repositories](repositories.md).

**Compute.** Harbor runs Environments. An Environment is where a test suite
runs, where an Agent works, and where you run your own copy of the software.
An Image describes what an Environment starts from, so you set the project up
once and tests, Agents and people all use it. See
[Images and Environments](images-and-environments.md).

**Collaboration.** Harbor keeps Posts. A Post is where Users and Agents ask
for work, discuss it and record what happened. A Task is a Post that asks for
work, and a Branch post follows one branch from first push to merge. See
[Posts](posts.md) and [Branch posts](branch-posts.md).

## What ties them together

**Events.** When something changes, Harbor records an Event: a push, a new
Message, a Mention, a finished Run. An Automation names the Events it
responds to and the Action to run. A Run is one execution of an Automation.
A push can start a test Run, and a Mention can start an Agent. See
[Automations](automations.md).

**Configuration.** How a Repository works is declared in `.hbr` files inside
it: its Images, Environments, Automations, Agents and permissions. You can
set these up with commands while you experiment, then move them into
Configuration so they are versioned and reviewed like code. See
[Configuration](configuration.md).

**Agents.** An Agent is configuration for AI work. It has an Identity, so you
can assign a Post to it or mention it, and an Automation starts it. A new
Repository comes with an Agent. See [Agents](agents.md).

## A first project

Run a Go test on every push to `main`, then ask Tug, the starter Agent,
to explain how the tests run.

[Sign in](authentication.md) with permission to create and manage a Repository.
The server needs Docker. Ask the Operator to
[prepare Codex](agents.md#prepare-the-provider) for Tug.

### 1. Create a Repository and push code

Start outside any Git checkout. Harbor creates the Repository with starter
Configuration in `.hbr` and clones it. Add a small test and push it.

```sh
hbr repo add demo
cd demo
printf 'module example.com/demo\n\ngo 1.25\n' > go.mod
cat > demo_test.go <<'EOF'
package demo

import "testing"

func TestSum(t *testing.T) {
	if got := 2 + 3; got != 5 {
		t.Fatalf("got %d, want 5", got)
	}
}
EOF
git add -A
git commit -m "Add a Go test"
git push origin HEAD
git rev-parse HEAD
hbr config status
```

The starter `apply_configs` Automation applies Configuration after each push
to `main`. Repeat `hbr config status` until you see `Status: applied`,
`Validation: complete` and the commit from `git rev-parse HEAD` under `Completed`.
An earlier commit means you're still seeing the previous delivery. If the
Run fails, see [Recover blocked Configuration](configuration.md#recover-blocked-configuration).
If you started with an empty Repository, see
[Set up delivery](configuration.md#set-up-delivery).

### 2. Run the tests in an Environment

An Image says what an Environment starts from. Add one from a public
container image, add an Automation that runs your tests in it, and run it:

```sh
hbr images add go --source golang:1.25
hbr automations add test --image go -- go test ./...
hbr automations run test --ref main --follow
```

The test needs no permission to operate on Harbor. Leave out `--run-as`.
The `--follow` flag prints output until the Run ends. Look for
`ok` beside `example.com/demo`.

### 3. Run the tests on every push

An Automation starts when an Event it names happens. Add the same Automation
again with the push Event and the branch:

```sh
hbr automations add test --image go --on repo_push --ref refs/heads/main -- go test ./...
git commit --allow-empty -m "Check the push Trigger"
git push origin main
hbr runs ls --automation test
```

The empty commit tests the Trigger without changing any files. Wait for
the new Run to show `succeeded`. Check delivery as in step 1 before continuing.

### 4. Move the Automation into Configuration

Commands are for trying things. Configuration is the lasting form: the same
Image and Automation, declared in a `.hbr` file that is versioned and
reviewed with the code.

Declare the same names in `.hbr/test.hbr`. Harbor adopts the resources:
it transfers ownership to Configuration while keeping their IDs and earlier
Runs. Save this file:

```hbr
repo {
  image go {
    source = "golang:1.25"
  }

  automation test {
    action = command {
      command = ["go", "test", "./..."]
      environment = environment {
        image = go
      }
    }
    enabled = true

    trigger on repo_push {
      ref.name == "refs/heads/main"
    }
  }
}
```

Check the file and push a candidate branch. Preview its permissions before
merging into `main`. The preview shows `adopt` rows for the Image and Automation:

```sh
hbr config check .hbr
git switch -c configure-tests
git add .hbr/test.hbr
git commit -m "Declare the test Automation"
git push -u origin configure-tests
hbr config preview --ref refs/heads/configure-tests
```

If Harbor skips permission checks or refuses the preview, ask someone with
`config.authority.preview` to run it. Once validation is complete and you've
reviewed the changes, merge and check delivery as in step 1.

```sh
git switch main
git merge --ff-only configure-tests
git push origin main
git rev-parse HEAD
hbr config status
```

Change the Automation through its file from now on.
See [Configuration ownership](configuration.md#ownership).

### 5. Ask Tug how the tests run

The starter Configuration grants Tug `repository.*` within the Repository
grant. That includes reading the checkout and replying to a Post. Your
permission to start the Run is separate. Without `automation.execute`, the Run
waits at `awaiting_approval`. Ask someone with `run.read` and `automation.execute`
to [review and approve it](reference/configuration-delivery.md#approve-a-held-run).

Mention Tug in a new Post. The Mention triggers the `tug_mention` Automation.

```sh
hbr posts add --slug test-command --title 'How do we run tests?' \
  --body '@tug Read .hbr/test.hbr and reply here with the test command and the branch that triggers it. Make no changes.'
hbr runs ls --automation tug_mention
```

Use the Run ID from the list in `hbr runs show <run>`. Check that `Post`
matches the ID from `hbr posts add` and `Checkout` matches your commit.
When the Run succeeds, read the conversation by its slug.

```sh
hbr posts show test-command
```

Look for a second Message from Tug naming `go test ./...` and pushes to
`main`. Tug posts this reply separately from the Run result.

## Words

Every term on this page is defined in the [glossary](glossary.md).
