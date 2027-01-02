# cortex

**AI agents that get on with their work, whatever happens to the machines they are on.** Tell one what you want done, and it thinks, runs commands, changes files and starts helpers until it is finished.

## What it is for

A coding agent on your laptop stops when the laptop does. These live on several machines: everything that an agent hears and does is saved on most of them before it is acted on (say `"copies": 3`). If a machine dies, another one reads what has been
done so far and goes on from there.

- **It spreads work out.** One agent can have a hundred tests run on all machines at once, and hand parts of its work to helpers.
- **It is careful with what must not be done twice.** If a machine was lost halfway through, say while publishing something, the agent is told, and looks before it tries again.
- **Claude Code can do the thinking**, with the subscription that you have, each step in a [capsule](https://github.com/Maplesoup/blood-capsule) of its own. Changes only reach your project once your tests pass. Or use a key for Anthropic's API.
- **Keys stay out of it**: they are in no agent, in nothing that is saved, and in no message.

Use it for long or wide jobs that should finish by themselves. For a question and an answer call the model directly.

It is built from the other libraries here, and uses no more of them than any program can: [cells](https://github.com/Maplesoup/blood-cells) for the agents, [helix](https://github.com/Maplesoup/blood-helix) for what they remember, [capsule](https://github.com/Maplesoup/blood-capsule) for what they run, and
[graft](https://github.com/Maplesoup/blood-graft) to update them while they work.

It needs a Blood with a few additions: see [getting started](#getting-started). A prototype, for Linux on x86-64. Try it without a key: `sh apps/cortex/check.sh` runs three machines with a pretended model, and kills them one by one.

## Getting started

For Linux on x86-64 with glibc 2.38 or later, such as Ubuntu 24.04, and [Clang, LLVM and LLD 23](https://apt.llvm.org). It needs a Blood with a few additions, from [Maplesoup/blood](https://github.com/Maplesoup/blood/tree/actors-proto),
which `setup.sh` fetches.

```sh
git clone https://github.com/Maplesoup/blood-cortex && cd blood-cortex
sh setup.sh                    # fetches the compiler and what else it is built with into this folder
export PATH="$PWD/bin:$PATH"
blood test pkg/cortex
```

These try it for real, as whole programs:

```sh
sh apps/cortex/check.sh
sh apps/cortex/check_claude.sh
sh apps/cortex/check_elsewhere.sh
```

Your own program goes into a folder under `apps`. It is listed in `workspace.blood`, and has `Dep { name: "cortex", .. }` in its `package.blood`.

## Run it

Each machine has a folder with `cortex.json`:

    {"name": "north", "records": "/data/cortex.db", "copies": 3, "folders": ["/shared/app"], "key": "/private/key"}

| | |
|---|---|
| `name` | another one for each machine, or the name of the host if you leave it out |
| `records` | this machine's own file with what agents have been through, on its own disk. If you leave it out, `cortex.db` |
| `copies` | on how many machines that is kept, the same on all: 1, or 3 so that any one of them may be lost, or 5 for two. If you leave it out, 1. See [helix](https://github.com/Maplesoup/blood-helix) |
| `folders` | what they may work on here. Whoever offers a folder has to have the same files in it, so share these, too |
| `key` | a file with nothing but the Anthropic key. It is read when the node starts, and is in no actor and nothing that is saved |
| `also` | what else there is, such as `["browser"]`. Work that needs it goes only where it is |
| `elsewhere` | if this machine runs commands on files that others have, see below |
| `model`, `system`, `url` | another model, what it is told first, and another place for requests |

    graft build apps/cortex                                   # see pkg/graft
    graft run releases/cortexapp-1.so --at 10.0.0.1 --port 8100
    graft run --at 10.0.0.2 --port 8100 --join 10.0.0.1:8100  # on another machine
    cortex say 7 "Run all tests and fix what fails"             # agent 7, in the folder of any of these machines
    cortex show 7
    cortex stop 7

With three copies, nothing begins until three machines are there.

What is said to an agent while it works it hears at its next step.

## Where an agent lives

On the machine where somebody first spoke to it, as `records` says for all to see. If that machine is gone for three seconds, another one writes down that it lives there now, reads what it has
been through and goes on. Of several that try, one succeeds. If the old machine was only cut off, the old agent finds that somebody else has written the next entry, and stops.

All that an agent hears and does is written down before it is acted on. So nothing is lost with a machine, as long as most of the copies are there. If they are not, agents wait.

## With Claude Code and its subscription

An agent whose model is `claude-code`, or for example `claude-code/opus`, has each step done by the `claude` command on some machine, in a
[capsule](https://github.com/Maplesoup/blood-capsule) of its own. It runs as it is, with its own tools, and goes by the subscription that its token is for. In `cortex.json`:

    {"copies": 3, "folders": ["/shared/app"], "model": "claude-code", "check": "npm test",
     "claude": {"token": "/private/token", "at_once": 4, "may": {"cache": ["/home/me/.npm"], "sites": ["registry.npmjs.org"]}}}

Each machine needs `claude`, the command `capsule` and `bwrap` 0.11 or later.

- `check` has to go well before anything that was changed comes to the folder. If it does not, Claude Code is told why and has another go, four in all. After
  that nothing is applied, and the agent says what it was. Without a check all comes that does not clash.
- **Several may work on one project at once** (`at_once`, and on several machines). If two change the same file, the first is applied, and the other hears of it
  and does its work again on top.
- In the sandbox Claude Code may do everything, and nobody is asked: it sees the project, its token, and what `may` names, and reaches only
  `api.anthropic.com` and the sites there. `may` takes `read`, `cache`, `write`, `sites`, `env`, `memory`, `processes`, `space` and `in_memory`, as in [capsule](https://github.com/Maplesoup/blood-capsule).
- `token` is a file with what `claude setup-token` says: call that once, where there is a browser, and give the file to every machine. It lasts a year, is
  read each time, so that another may take its place at any time, and gets into no actor, no talk and no release. Without it `CLAUDE_CODE_OAUTH_TOKEN` counts.
  Keys for the API in the environment are kept from it: they would be used instead, and paid for apart.
- A machine that has no token gets no such work. One whose subscription is used up rests for five minutes, and what it was at goes to another.
- If a machine goes away, so does what was not applied yet, and another machine starts again. After three times in a row the agent gives up.
- A step may take two hours. What is said meanwhile is heard at the next step.
- Sessions are on the machine where they were, in `.agents/sessions`. Another gets all that was said as text, but not what was read and tried.
- What `.gitignore` names stays in the sandbox and is gone after the step, `node_modules` for example. Have what is needed in the folder, or in a cache.

`"sandbox": false` lets it work on the folder itself, with all rights that the node has. Then `claude auth login` will do instead of a token, files may be changed, and
commands run only as far as its settings or `"args"` permit.

`sh apps/cortex/check_claude.sh` tries all this with a pretended command. [k8s](apps/cortex/k8s) has what it takes on Kubernetes: the token is a
secret that every new pod gets, and nodes find each other and name themselves.

### Helpers

Claude Code's own subagents live in one step on one machine, and are gone with it. So they are switched off, and it gets tools that start agents in their place:

| Tool | |
|---|---|
| `start` | another agent does a task, on whichever machine has a hand free |
| `message` | says something to one while it works. A helper has this too, for its agent |
| `check` | what one has said and done up to now |
| `stop` | ends one |

- A helper begins with the files of its agent **as they are at that moment**, whether they are in the project yet or not.
- What it changes goes to its agent and not to the project. It is put into the agent's files when the helper is done. If both have changed the same file, that stays as the agent has it, and the agent is told
  where the other version lies. Then all of it gets to the project at once, after the `check`.
- The agent need not wait. It may end its answer, which frees the machine, and goes on when a helper says something or is done. If it is at work then, it hears of it after the next tool call.
- Its turn is over once its helpers are done or stopped. Stopping an agent (`cortex stop 7`) stops them too.
- If the machine of a helper or of its agent goes away, each goes on elsewhere by itself, and they still find each other.
- Helpers have no helpers. Each needs a hand of a machine (`at_once`), and the subscription pays for it like for any other step.
- What `.gitignore` names does not go along, and no more than 64 MB of changes do. They are kept with what agents have been through, and not tidied either.

This needs the command `cortex` in the `PATH` of each machine. Without it, and with `"sandbox": false`, Claude Code keeps its own subagents. An agent that uses the API has the tool `helper` instead: that one
works on the project itself, and its agent waits for it.

## Running things on another machine

One machine works on the files, others run commands on them: builds, tests, whatever takes long or needs something that is only there. They do not need the folder. Each that
is to do so says how many at a time, and what these may use, as in `may` above:

    {"name": "south", "copies": 3, "folders": [], "also": ["gpu"], "elsewhere": {"at_once": 4, "may": {"cache": ["/home/me/.npm"]}}}

In the sandbox of an agent there is then a command, and the agent is told of it:

    elsewhere 'npm test'                                    # on any such machine
    elsewhere --each "api web cli" 'npm test -w {item}'     # one for each, on as many as there are
    elsewhere --on gpu --bring out 'python train.py'        # where there is a `gpu`; `out` comes back

It works as a check, too: `"check": "elsewhere npm test"`.

- The other machine sees the files **exactly as they are in the sandbox at that moment**, changed ones and ignored ones included, and only `.git` is missing. It runs the
  command in a sandbox of its own.
- Only what a machine does not have yet is sent. The first time that is the whole project; `leave` in `claude` names what is not to be sent, such as `target`.
- What the command says comes back, and it ends with 0 if all went well, or else with 1. What it makes stays there, but for what `--bring` names. That takes the place of what is here; what
  was removed there stays here.
- If the machine goes away, another starts the command anew. So it should do no harm to run it twice.
- None of this knows Claude Code: see `elsewhere_in` and `serve` in `elsewhere.blood` for another harness. The machine needs the command `cortex` in its `PATH`.

`sh apps/cortex/check_elsewhere.sh` tries this on three nodes of which one has the files.

## In a program of your own

`beside.blood` begins with a whole program. How something gets in, by an API, a clock or a queue, is up to you. From there it is `cortex.tell(p, 7, text, settings)`, which is `true` once it
is saved, and `cortex.talk(p, 7)`, with `cortex.shown` for people and `cortex.rests` to see whether it is done. The commands above are an example of that, in `apps/cortex`.

An actor says something to agent 7 with `ctx.run(cortex.Outside.job_put(7, cortex.Input { key, text, settings }), std.time.seconds(10), ..)`, which
answers `true` once it is saved. The same `key` counts once, so ask again if no answer comes.

## Work

A piece of work is a command, or a tool that works on files. `spread` makes one of each item. Machines take pieces when they have a hand free.

- What is done is saved, and not done again.
- If a machine goes away, what it was at goes to another **only if the model said that this does no harm** (`repeat`). Otherwise the model
  hears that it was interrupted and may have been carried out, and looks for itself.
- A command on a machine whose node has died may still run to its end there.

## What it does not do

- **Commands of agents that do not think with Claude Code are not in a sandbox.** They may do whatever the node may. Files are only read and written inside the agent's folder, but a command is
  not bound by that. Whoever may write to the folder of a machine, or gets at the ports of the nodes, may have commands run.
- Long talks are not summed up: one ends when the model can take no more.
- Answers come whole and not word by word. No pictures. One provider.
- A new release changes agents while they work, and back. The commands that are under way then count as interrupted, as if their machine had gone away.
- What agents have been through is never tidied. All of it has to fit on each machine that keeps a copy.
- The output of a command is held in memory until it ends.

What comes from opencode is in [NOTICE.md](pkg/cortex/NOTICE.md).
