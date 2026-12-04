---
name: writing-anti-ai
description: Draft and revise prose for human readers in Russian or English. Use for technical explanations, lab hypotheses, results, research manuscripts, reports, and edits for clarity, flow, or natural wording. Establish the reader's question and the argument before polishing sentences.
version: 1.1.0
author: gaoruizhang
license: MIT
tags: [Writing, AI, Anti-AI, Humanizer]
---

# Writing Anti-AI

Write so the intended reader can follow the argument and tell what the evidence supports.

## Start with the reader and the evidence

Read the latest author version and the relevant comments. Identify what the reader came to find out and what they should understand or decide after reading. For a revision, work within the requested scope. Change a neighboring sentence only if the requested fix breaks a transition or creates a contradiction.

For research prose, locate the source of the result and read the comparison it actually establishes. Keep the metric, conditions, uncertainty and claim strength. Explain unfamiliar terms and notation where the reader first needs them. Use the same name for the same object throughout. Keep the author's technical vocabulary when it already works.

## Put the argument in order

- Give each paragraph one job. Start with the question, observation or object that connects it to what the reader already knows. Use the rest of the paragraph to develop that point with a reason, measurement or example.
- Put the decisive comparison where it answers the question. Give enough setup to understand what changed, what stayed fixed and how the outcome was measured. Then explain what the difference establishes in that setting. Keep the qualification next to the claim it limits.
- Give the next paragraph a reason to exist. Name the uncertainty a control resolves or the observation that prompted the next test. If the connection already follows from the sentences, let them stand.
- For a section that grew through many edits, read the headings and first sentences in order. Say in a few words what each paragraph contributes. Move or repair a paragraph whose role is missing, duplicated or out of order. Use the reverse-outline method in `reverse-outline-flow-check` for a longer passage. Keep the outline inside the editing process unless requested.

For a lab hypothesis, follow the evidence and figure rules in the current laboratory canon. For a manuscript, apply the relevant section of `ml-paper-writing`.

## Edit the sentences

Use a concrete subject and a verb that says what happened. Remove lead-ins like «стоит отметить» and “it is important to note” when the sentence stands on its own. Replace an invented label with the thing it refers to. Name the source where an attribution matters. Read the hard passage aloud, including the heading and figure caption, and rewrite any sentence that could describe an unrelated experiment.

Choose sentence length by what belongs together. Keep necessary detail even when it takes another sentence. Preserve the author's voice and stated judgments. Use the effects, controls and decisions in the source to carry the emphasis.

In new LaTeX prose avoid em dashes and semicolons as clause joiners. Use wording to carry emphasis. Preserve markup required by math, notation, source quotations and the document format.

## Verify the revision

Read the revised part in place. A reader should be able to identify the question, what the evidence says, and where the claim stops. Compare the diff with the latest author version and the request. Recheck numbers, negations, uncertainty, citations and links that the edit touches.

## Further references

- [English patterns](references/patterns-english.md) and [phrases to cut](references/phrases-to-cut.md)
- [Chinese patterns](references/patterns-chinese.md) and [examples](examples/chinese.md)
- [English examples](examples/english.md) and [Wikipedia source notes](references/wikipedia-source.md)

The original MIT skill drew on Wikipedia's [Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing). The revision uses the reader and argument checks in [writing-clearly](https://github.com/fockus/writing-clearly), [Purdue OWL's reverse outlining](https://owl.purdue.edu/owl/general_writing/the_writing_process/reverse_outlining.html) and [Gopen and Swan's The Science of Scientific Writing](https://www.cs.tufts.edu/comp/105-2015s/readings/sci.html).
