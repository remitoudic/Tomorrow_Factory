# User Guide: Why and How to Use the Tomorrow Factory

This guide is for everyone who wants a change in a software product: owners, project managers, and developers. You do not need to read or write code. Only the setup at the end is a job for someone technical, and it is done once.

- [What it is](#what-it-is)
- [Why use it](#why-use-it)
- [When to use it, and when not](#when-to-use-it-and-when-not)
- [Your first change, step by step](#your-first-change-step-by-step)
- [What to check before you say yes](#what-to-check-before-you-say-yes)
- [What to type](#what-to-type)
- [If something stops](#if-something-stops)
- [Questions people ask](#questions-people-ask)
- [Setup, once](#setup-once)

## What It Is

The Tomorrow Factory is an assembly line for software changes. You describe a problem or an idea. AI assistants then plan the change, build it, test it, and check each other's work. At the end, you get a finished proposal with proof that it works, and you decide whether it goes into the product.

It is not a separate app. It is a set of instructions and checks for the AI assistant that you already use, such as Claude Code, Cursor, or Gemini CLI.

## Why Use It

An AI assistant in a chat can write code quickly. The difficult part is to know whether you can trust the result. The factory is made for this part.

| With a chat alone | With the factory |
|---|---|
| The AI says "done", and you have to believe it | You get test results and screenshots |
| The AI checks its own work | Another AI model reviews it |
| Changes can get mixed up | Each change has its own separate workspace |
| After a week, nobody knows why something was changed | The plan, the review, and the report are saved |
| An unclear request leads to a guess | Important open questions come back to you |

## When to Use It, and When Not

**Good for**

- Bugs that you can describe: "The search finds nothing for names with ü."
- Small and medium features with a clear goal: "Customers can download their invoice as a PDF."
- Changes where you want proof and a record

**Less suited for**

- Ideas that are still vague. Talk them through first, for example with `/grilling`.
- Very large projects in one piece. Split them into several small requests.
- Emergencies in which every minute counts. The checks take time.

## Your First Change, Step by Step

In this example, customers of a web shop cannot find products with "ü" in the name.

### 1. Describe the problem

Open your AI assistant in the folder of your project, and write in your own words:

> Create a GitHub issue: the search finds nothing for names with ü, ö, or ä. A customer searched for "Müller" and got no result.

The assistant writes a clear request and saves it on GitHub as an *issue* with a number, for example **12**.

**A good description says:**

- what happens now
- what should happen instead
- one real example

Leave out passwords and customer data.

### 2. Start the factory

> /issue-solving 12

### 3. Let it work

| Step | What happens |
|---|---|
| **Plan** | It writes down what has to work at the end |
| **Build** | It makes the change in a separate workspace. Your product stays as it is |
| **Test** | It runs the automated tests and proposes the change on GitHub as a *pull request* |
| **Review** | Other AI tools look for mistakes, and the problems they find are fixed |
| **Prove** | It tries the change as a user would and adds a report with screenshots to the issue |

You can do something else in the meantime. If an important decision is missing, the assistant asks you.

### 4. Decide

Look at the report and the review. Then choose:

- **Yes:** open the pull request on GitHub and click the merge button. "Merge" means that the change becomes part of the product.
- **Not yet:** tell the assistant what is missing, in your own words.
- **No:** close the pull request. Your product has not changed.

> **Important:** in many projects, a merge puts the change online at once. If you are not sure about yours, ask before your first merge.

### Let the factory merge for you

If you trust the process, start with this command instead:

> /issue-shipping 12

It does the same work, and then it merges the change itself, but only if every check has passed. Use it when nobody has to look at the result first.

## What to Check Before You Say Yes

You do not need to understand the code. Four questions are enough:

1. **Is it what I asked for?** Compare the screenshots with your request.
2. **Did every step pass?** The report says "Passed" or "Failed" for each step.
3. **Is the review finished?** It should be approved. If remarks were accepted, the reason is given. Does it make sense to you?
4. **Are questions still open?** Answer them before you merge.

Take more time for changes to payments, personal data, legal texts, or anything that deletes data.

## What to Type

| You want to | Type |
|---|---|
| Make an unclear idea clear | `/grilling`, then describe the idea |
| Report a bug or a wish | "Create a GitHub issue: …" |
| Have an issue solved and decide yourself | `/issue-solving 12` |
| Have an issue solved and merged | `/issue-shipping 12` |
| Have a change reviewed again | `/issue-review 12` |
| Remove workspaces that are no longer needed | `/clean-wt` |

`12` stands for the number of your issue. If your assistant has no such commands, say it in words: "Solve issue 12 with the skill issue-solving."

## If Something Stops

A stop is normally a good sign: a check has found something. The assistant tells you the reason.

| What you see | What it means | What you can do |
|---|---|---|
| A test failed | The change does not work yet, or it broke something else | Ask the assistant to fix it |
| The review asks for changes | Another AI found a problem | Let the assistant fix it. A new review follows |
| An open question | The request can be understood in more than one way | Decide, and answer in one sentence |
| The merge button is blocked | A required check or review is missing | Ask the assistant what is missing |
| Nothing happens for a long time | The computer may be asleep or offline | Wake it up and type "continue" |

Do not ask the assistant to skip a check only to finish faster. If a check is wrong, have the check fixed.

**Small changes without a review.** A project can require a review for every change. For a small text correction, an administrator of the project can make an exception after looking at it. They type this in their own terminal window, not in the chat (`61` is the number of the pull request):

```bash
factory review --release 61 --reason "typo"
```

## Questions People Ask

**Can it break my product?**
The work happens in a separate workspace, so nothing changes before the merge. After that, a mistake is still possible, as with any software. The checks make it less likely, but they do not replace your own look at the result.

**Who sees my code?**
The companies behind the AI tools that you use, and that includes the tools that do the review. For a client's project, first check which tools you are allowed to use. The setting `FACTORY_REVIEWERS` limits the review to these tools.

**What does it cost?**
The factory has no price of its own. You pay for the AI tools that it uses. Each review uses more of their quota.

**How long does it take?**
That depends on the size of the change and on the tests of your project. Keep the computer switched on, online, and awake.

**Can several changes run at the same time?**
Yes. Each one has its own workspace. Start with one until you know the process.

**What can it not do yet?**
For example, it does not have its own security check, and it does not watch the product for problems over time after a release. See [what is planned](../README.md#what-works-today-and-what-is-planned).

## Setup, Once

Ask a developer to do this part. The details are in [Setup for Developers](../README.md#setup-for-developers).

**Once per computer**

1. Download the factory from GitHub.
2. Run `./sync_skills.sh` in its folder, so that your AI assistants know the commands.
3. Install and sign in to at least two AI tools with different models: one builds, the other reviews.

**Once per project**

1. Copy `factory.config.example.env` into the project folder as `factory.config.env`.
2. Fill in how the project is started and tested. Without tests, the factory cannot check much.
3. For client projects, choose the tools that may review the code.

**Then start small.** Take one real but harmless bug, run `/issue-solving`, and look at the result together.
