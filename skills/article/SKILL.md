---
name: article
description: Use when starting, staging, previewing or publishing a blog article for N8's Notions on n8builds.dev, or when adding a visual (diagram, cartoon, X post, video) to one. Gives the standard every article must meet, the steps from draft to live, and the checks after publishing.
---

# An article from draft to live

Written after "Beyond Prompting" (December 2026), where each item below was learned by breaking it once.
The site code is in `~/n8builds/n8builds-web`, the Studio in `~/n8builds/n8builds-studio`, drafts and pictures in `~/projects/writing/<slug>/`.
`docs/SANITY.md` in the site repo is the reference for fields and refresh; this playbook is the order of work.

## The standard: what every article gets

These are built into the site and Studio, so a new article gets them by using the fields, not by new code.

- **Text:** the body, a TL;DR of at most three sentences, sources with links.
- **Pictures:** a caption and alt text on each; a phone version (`mobileImage`) for any picture whose text is too small at 390 wide; `displayWidth` for small pictures.
- **Animated diagrams (SVG):** always with a still version (`stillImage`, and `stillMobileImage` when there is a phone version).
  The site shows the still first, plays the animation from its first frame when the diagram is half in view, and keeps the still for readers with reduced motion.
  An animated SVG without a still loops from page load and ignores reduced motion: do not publish one.
- **SVG text is outlines:** an SVG shown as a picture cannot load web fonts, so text is converted to outlines before upload (`tools/salvaged-2026-12-03/outline.mjs` in the writing repo).
- **X posts:** the X post block; `autoplay` for a video that should play muted on a loop, `hideQuote` to drop a quoted post.
- **Share picture, Copy Markdown, RSS, sitemap:** automatic.

A visual that needs something the fields cannot do is a site feature: one pull request, tested against the deployed site with the real post or video, never a stand-in.

## Steps

1. **Snapshot first.**
   Every version the owner shares is saved to `~/projects/writing/<slug>/drafts/` before any reply.
   Never edit his own Google Docs; a round of edits is a new doc in the article's Drive folder.
2. **Structure before visuals.**
   Until he says the structure is done, a visual is a one-line placeholder in the text.
3. **Visual pass.**
   He picks which placeholders get a visual and the style.
   For each SVG: outlines, phone version if needed, still version, then upload all of them.
4. **Stage in Sanity as a draft.**
   Write only to `drafts.<slug>`; never publish, unpublish or discard for him.
   Publishing goes live at once (site, feed, sitemap) and queues the newsletter email, so it is his button.
5. **He previews the real page.**
   The preview is the unpublished draft on n8builds.dev, opened with the Studio's Preview button.
   Copy Markdown is off in draft preview by design.
   If a second preview exists (a hosted page), say in every reply what each one holds and what is held back.
6. **He publishes.**
7. **After publishing, the same hour:**
   - Check the lists show it: `/`, `/blog`, `/blog/rss.xml`, `/sitemap.xml`.
     If not, send the signed refresh from `docs/SANITY.md` ("When a publish does not show") and look in the Worker's logs for a delivery from Sanity: the webhook is what should have done it.
   - Run `npm run check:post -- <slug>` in the site repo and read the whole result.
   - Run the same check on a Mac: `gh workflow run safari-check.yml -f slug=<slug>` in the site repo, then read its result.
     There a video that does not play in Safari's engine is a failure, not a warning.

## What cannot be verified from the PC

- **Video in Safari.**
  The test Safari engine on Linux (Playwright WebKit) catches layout and script differences, but its video decoder is not Apple's: it fails on MP4s that play in real Safari.
  A video check that fails only there is "unverified", not "broken" and not "fine"; the Mac run gives the real answer.
- **A real iPhone.**
  The Mac run is desktop WebKit with Apple's video player: the same engine as the phone, not the phone.
  Do not ask the owner to check on his phone what the Mac run already answers.
- **His draft preview.**
  Agents cannot open the Studio preview; state what was loaded and verified by query, and what only he can see.

## Lessons that are easy to repeat

- A test that measures the newest post's text will fail on the next publish; tests measure layout with fixed sample text.
- A stand-in clip proved nothing about an X video: X's video host refuses requests that carry another site's address.
- Safari keeps one animation clock per picture address, so a restart needs a changed address, not the same one again.
- Before acting on "remove this one", restate in one line what will change.
- The owner cuts punchlines, similes and claims he cannot check; see the `writing` playbook for his voice.
