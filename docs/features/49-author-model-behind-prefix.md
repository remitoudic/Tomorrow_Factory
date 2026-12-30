---
title: "Recognise the author's model when the company is a prefix"
type: bug
---

## 1. Problem

### What is wrong

`/issue-review` promises that the model that wrote the code never reviews it. The check fails when a model name has the company only before the slash. Reproduced on `main`:

| Author | Reviewer | Recognised as the same model |
|---|---|---|
| `DeepSeek V4` | `deepseek/v4` | No |
| `Mistral Large` | `mistral/large` | No |
| `DeepSeek V4` | `deepseek/deepseek-v4-pro` | Yes |

In the first two rows, the author's model reviews its own code, and the result counts as a review by another company.

### What changes

The company is found in every part of the model name, so the author's model is recognised in all three rows.

### Causes

`company()` in `run_reviewers.py` reads only the text after the last slash.

## 2. Solution proposed

### Description

The company is searched in the last part of the name first, then in the parts before it, from right to left. Google, Amazon, Microsoft, and Nvidia also offer models of others, so their name before the slash only counts when the model has no name of its own, such as `pro`. A model that is offered by another company's service keeps its own company: `google/claude-opus` stays a model of Anthropic, and `nvidia/newlab-2` does not become a model of Nvidia.

### Validation criteria

- [ ] `deepseek/v4` and `DeepSeek V4`, `mistral/large` and `Mistral Large`, and `openrouter/deepseek/v4` and `DeepSeek V4` count as the same model.
- [ ] `google/claude-opus` is a model of Anthropic, and `x-ai/grok-4.7` is a model of xAI.
- [ ] `deepseek/v4` and `mistral/large` count as models of different companies.
- [ ] A review with `--author "DeepSeek V4"` does not start a reviewer with the model `deepseek/v4`.
- [ ] A model of another company is not refused because of the service that offers it: `nvidia/newlab-2` and `nvidia/nemotron` are different models.
- [ ] Another model of the author's company can review: `Mistral Large` and `mistralai/mixtral-8x7b-instruct` are different models.
- [ ] A word of the service, such as `ai` or `github-copilot`, does not make two models the same.
- [ ] All pairs that were recognised correctly before still are.

## 3. Implementation plan

1. Change `company()` in `skills/03-verify/issue-review/scripts/run_reviewers.py` to check the parts from right to left, with a list of the companies that offer models of others.
2. Add the names from the validation criteria to the comparison test.

## 4. Testing strategy

#### Manual testing

Run this in a disposable test repository.

1. Set a reviewer with the model `deepseek/v4` and run `factory review 1 --author "DeepSeek V4"`.
   - Pass: The reviewer is not started, because its model wrote the code.
   - Fail: The reviewer runs, and its result counts.
2. Run the same review with `--author "Claude Opus"`.
   - Pass: The reviewer runs and is shown as a model of another company.
   - Fail: The reviewer is not started.

#### Unit tests

- `tests/test_issue_review.sh`: the name pairs from the validation criteria.

#### Integration tests

- `tests/test_issue_review.sh`: a review round with the author's model behind a prefix does not start that reviewer.

#### End-to-end tests

Not applicable: this is command-line tooling with no browser UI.
