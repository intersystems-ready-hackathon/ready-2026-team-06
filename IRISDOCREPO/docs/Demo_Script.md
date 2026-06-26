# IRIS Doc — Leadership Demo Script

**Duration:** 5 minutes
**Audience:** Leadership, project managers, or business stakeholders
**Goal:** Get a follow-up conversation about investing in or piloting the product

---

## Before the Meeting

- Have the React UI open at http://localhost:3000
- Have DOCAI namespace selected
- Have DOCAIPKG.FoundationProduction selected in the Component dropdown
- Have two pre-generated PDFs ready to show — one Developer, one Project Manager
- Have the architecture overview printed or on a second screen

---

## The Opening (30 seconds)

*"I want to show you something I built. Before I do — quick question. How long does it take your team to write documentation for a new interface? A new HL7 feed, a new production, a new data transformation?"*

Let them answer. Common answers are "days", "weeks", or "we don't really do it."

*"Right. And when something breaks at 2am, does the on-call engineer have documentation in front of them that tells them exactly what that interface does and what would happen if they turn it off?"*

Let them answer.

*"This solves both of those problems."*

---

## The Live Demo (3 minutes)

### Part 1 — Show the chat (45 seconds)

Point to the chat panel.

*"This is a conversational interface connected directly to your live IRIS instance. Watch what happens when I ask it a question."*

Type: **"What productions are available in this namespace?"**

Wait for the response. Then type:

**"Are there any DTLs being used in this production?"**

*"It's not looking things up from a database or a document someone wrote. It's reading your live configuration right now, in real time. Every answer reflects what is actually in your system at this moment."*

---

### Part 2 — Generate a document (90 seconds)

Point to the sidebar.

*"Now watch this. I'm going to ask it to generate full documentation for this production."*

Make sure Audience is set to **Project Manager**. Click **Download**.

While it generates (30-60 seconds):

*"It's reading every component, every configuration setting, every data transformation that this production references — and it's writing documentation that explains not just what each piece is, but why it exists and what would break if it were removed."*

When the PDF downloads, open it.

*"This is a Project Manager version — no technical jargon, business language only. Watch."*

Point to the executive summary line at the top. Point to the impact section.

*"Now let me show you the same production documented for a developer."*

Switch Audience to **Developer**. Show the pre-generated developer PDF.

*"Same data source. Two completely different documents. One for someone managing a project, one for someone building or maintaining the system."*

---

### Part 3 — Show the template feature (30 seconds)

*"And if your organization already has a documentation standard — a Word template you're required to use — you can upload it here and every document generated will follow that exact structure and tone."*

Point to the template upload zone.

*"We built this because documentation standards matter in healthcare. Regulatory audits, onboarding new engineers, troubleshooting at 2am — all of it gets easier when the documentation actually exists and is consistent."*

---

## The Close (1 minute)

*"What you just saw took about 45 seconds. The manual equivalent — a developer sitting down to document that production, every component, every setting, every transformation — would take anywhere from half a day to two days depending on complexity. And it would be outdated the moment someone changed a setting."*

*"This is always current because it reads from the live system every time."*

Pause.

*"I built this in [X days/weeks] during the hackathon. What I'd like to talk about is what it would take to pilot this against one of our real productions — something your team owns. If it saves even one hour per interface per month across our portfolio, the math works out quickly."*

---

## Anticipated Questions and How to Answer Them

**"How secure is this?"**
*"Right now this is a prototype — credentials are hardcoded for the demo environment. Before any production use, authentication would be the first thing we add. The architecture supports it — it's a REST API, so standard OAuth or SSO integration is straightforward."*

**"What does it cost to run?"**
*"The AI piece uses OpenAI's API — it's priced per use, not a flat subscription. Generating one full production document costs roughly a few cents. For a typical team generating documentation a few times a week, we're talking dollars per month, not thousands."*

**"Can it connect to our real IRIS instance?"**
*"Yes — that's exactly what I'd want to pilot. It connects over the standard IRIS web gateway, the same way the Management Portal does. There's no special configuration needed on the IRIS side."*

**"What's still missing before this is production-ready?"**
*"Three things: authentication so users log in with their own credentials, persistent conversation history so engineers can return to previous sessions, and a proper deployment so it doesn't run on a laptop. All three are well-defined engineering problems — none of them are blockers for a pilot."*

**"Who else would need to be involved?"**
*"For a pilot — just one IRIS environment, one production to test against, and an hour with whoever owns that production to validate the output. It doesn't require infrastructure changes or a procurement process."*

---

## What Success Looks Like

You don't need them to say yes to anything today.
Success is: *"Can you show me what this looks like with one of our actual productions?"*

That's the follow-up conversation that matters.
