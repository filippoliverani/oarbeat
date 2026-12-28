// Every string here must appear in README.md as written: `npm run build` fails, naming it, when one
// does not. Change README.md and this file together. No other kind of value goes in this file.

export const repository = "https://github.com/filippoliverani/oarbeat";

export const license = "MIT License";

export const deploySources = "Heroku, GitHub Deployments or a webhook that any CI can call";

export const hosting = {
  process: "One web process that is always on",
  database: "A PostgreSQL database",
  containers: "Fly, Render, Kubernetes, Kamal",
};

export const signIn = "only members of the organization or team you name can get in";

export const levels = "Elite, High, Medium or Low";

export const change = "Change is stated in words against the previous period of the same length";

export const fewRecords = "A number from fewer than 5 records is grayed out and says so";

export const attribution = {
  marks: "mark each pull request as human, AI-assisted or agent work",
  sources: "Co-authored-by commit trailers, PR labels or author logins",
  filter: "the pages about pull requests also filter by attribution",
};

export const pages = {
  deliveryRework: "The rework rate is the share of deploys made while an incident was open",
  deliveryMoves: 'Under each DORA tile, "What moves this" lists the numbers that tend to move it',
  flow: "Flow splits cycle time into coding, pickup, review and deploy",
  flowReviews: "time to first review, review rounds, reviewer load and the PRs waiting for a first review",
  codeHealth: "Code health shows PR size against a threshold you set, 14-day churn with the PRs whose lines were reworked, and the split of merged PRs by attribution.",
  codeHealthQlty: "With Qlty reports from your CI, Code health adds smells, technical debt and complexity per 1,000 lines on main over time.",
  hotspots: "Hotspots then ranks the files that change a lot and are hard to follow",
  deploys: "Deploys lists every production deploy by day, with what it shipped",
  deploy: "A deploy's page lists the pull requests it shipped with their lead time",
  inProgress: "In progress lists the Jira issues in progress, with their PRs nested under them.",
  inProgressBold: "Waiting for a first review, changes requested and CI failing are in bold, because they need someone.",
  largest: "Largest open PRs closes the page. It lists the five open PRs with the most lines changed, with their age, state and CI result.",
  inProgressAlt: "The In progress page: issues in progress with their PRs nested, each PR with its state, CI result, author and last activity",
};

// The start of a README alt text, up to where the desktop and phone captures stop showing the same thing.
export const alts = {
  delivery: "The Delivery page: the beat strip of production deploys over 90 days, with failed deploys marked by a cross, then the Deploys",
  flow: "The Flow page: cycle time split into coding, pickup, review and deploy, with a sentence naming the longest stage",
  codeHealth: "the PR size histogram against a 400-line threshold",
  deploys: "The Deploys page: production deploys grouped by day, each with its version, time, the PR it shipped, the PR count, lines changed and commit",
};

export const providers = {
  github: "pull requests, reviews, commits and CI results",
  datadog: "monitor alerts as incidents",
  datadogWithout: "the change failure rate counts rollbacks only, and time to restore and the rework rate show no number",
  jira: "issues and their full status history",
  qlty: "code analysis reports that your CI pushes after each main build",
  qltyAccount: "Oarbeat needs no Qlty account",
};
