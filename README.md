# Deploy and Host Tolgee on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/tolgee-server?referralCode=sLjDXb&utm_medium=integration&utm_source=button&utm_campaign=tolgee-server)

[Tolgee](https://github.com/tolgee/tolgee-platform) is an open-source localization platform for web and mobile apps, an alternative to Crowdin, Phrase and Lokalise. Translators work in a browser editor with screenshots and machine translation, and developers fetch the texts through SDKs for React, Vue, Angular, Svelte and others, a CLI, or a REST API. This template runs Tolgee 3.271.0 from the pinned official image, with an administrator account ready to use.

## About Hosting Tolgee

- **Closed to strangers.** The administrator is created on the first boot with a generated password, and sign-up is closed. People you invite can still join.
- **Its own Postgres.** Translations are stored in a separate Postgres service on the private network. Tolgee is retiring the database built into its image, so this template doesn't use it.
- **Screenshots are kept.** Screenshots and avatars are stored on a volume, so they survive redeploys.
- **Sized for the service.** Java's memory is set from the service's limit, so Tolgee starts and works with 1 GB.
- **A clear page instead of a crash loop.** If a variable is wrong or the database can't be reached, the site says what to fix and leaves your data alone.

## Common Use Cases

- Translating a web or mobile app without editing JSON, ARB, XLIFF or PO files by hand
- Letting translators change texts in the running app through Tolgee's in-context editor
- Keeping one source of texts for several apps, exported in CI with the Tolgee CLI

## Dependencies for Tolgee Hosting

- Postgres 17, included

### Deployment Dependencies

- [Tolgee source on GitHub](https://github.com/tolgee/tolgee-platform)
- [Tolgee documentation](https://docs.tolgee.io/)
- [Template source on GitHub](https://github.com/two-workspaces/tolgee-server)

### Implementation Details

**Sign in.** Set `TOLGEE_AUTHENTICATION_INITIAL_USERNAME` to your email address when you deploy. When the first deploy has finished (Tolgee takes a minute or two to create its tables), open the Tolgee service's domain and sign in with that address and `TOLGEE_AUTHENTICATION_INITIAL_PASSWORD` from the service's **Variables** tab. Change the password in your Tolgee account settings afterwards.

**Bring in your texts.** Create a project, then upload your existing files under **Import**. To connect an app, create an API key in the project and use it with a [Tolgee SDK](https://docs.tolgee.io/js-sdk/) or the [CLI](https://docs.tolgee.io/tolgee-cli/). The API address is your Tolgee domain.

**Add people.** Invite them in the organization's member page. Without email set up, copy the invitation link and send it yourself.

**Machine translation.** Set `TOLGEE_MACHINE_TRANSLATION_GOOGLE_API_KEY`, `TOLGEE_MACHINE_TRANSLATION_DEEPL_AUTH_KEY` or another provider's key from the [configuration reference](https://docs.tolgee.io/platform/self_hosting/configuration).

**Email.** Fill in the `TOLGEE_SMTP_*` variables for invitations and password resets. Railway allows outbound SMTP on the Pro plan only.

**Custom domain.** Add it to the Tolgee service in Railway, set `TOLGEE_FRONT_END_URL` to `https://your-domain`, and redeploy.

**Memory and cost.** Tolgee is a Java application and needs a service with 1 GB of memory; on Railway's Free plan, which allows 0.5 GB, it shows a page that says so. The Tolgee project recommends 4 GB or more for busy installations. In our tests a 1 GB service used about 750 MB and one without a limit about 1.2 GB, plus 0.2 to 0.3 GB for Postgres: roughly $10 to $15 a month at Railway's price of $10 per GB. A 1 GB memory limit in the service's settings keeps the bill at the lower end. A start takes one to three minutes, depending on the CPU your plan allows, and the site is down during a redeploy.

**Backups.** Translations are in Postgres, screenshots on the Tolgee volume. Turn on Railway's volume backups for both.

Notes and limits:

- Self-hosted Tolgee is free for commercial use with up to 10 seats. More seats, single sign-on and granular permissions need a licence key from Tolgee, see [their pricing](https://tolgee.io/pricing/self-hosted).
- The daily anonymous usage numbers Tolgee sends to its developers are off here. `TOLGEE_TELEMETRY_ENABLED=true` turns them on.
- Links to screenshots and uploaded images are signed, and the ones the API returns expire after 2 hours. Image links saved elsewhere before Tolgee 3.270.5 stop working; `TOLGEE_AUTHENTICATION_SECURED_IMAGE_RETRIEVAL=false` brings back open links.
- Sign-up, invitations and email changes accept only email addresses without accented letters.
- Only `/actuator/health` is public; Tolgee's metrics page is not.
- This template is independent of the Tolgee project. Tolgee is licensed under Apache-2.0 with a separate licence for its enterprise parts, and this template's wrapper files under MIT.

## Why Deploy Tolgee on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying Tolgee on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.
