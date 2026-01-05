# Personal HQ

Your creative command center. Writing, clients, projects, ideas - all in one place that AI can see and work with.

Built with the [Ralph Wiggum loop](https://awesomeclaude.ai/ralph-wiggum) philosophy: iterate toward good, don't aim for perfect.

## Quick Start

```bash
cd personal-hq

# See what you should focus on today
python3 system/scripts/chief_of_staff.py

# Manage invoices
python3 system/scripts/invoicing.py summary
python3 system/scripts/invoicing.py create "Client Name" 1000 "Description"

# Manage your blog
python3 system/scripts/blog.py list
python3 system/scripts/blog.py publish "draft-name"

# Email campaigns
python3 system/scripts/email_campaigns.py list
```

## Structure

```
personal-hq/
├── CLAUDE.md           # Instructions for Claude
├── writing/            # Your writing
│   ├── drafts/         # Work in progress
│   ├── published/      # Ready for the world
│   └── ideas/          # Seeds and sparks
├── clients/            # One folder per client
├── projects/           # Personal projects
├── invoices/           # Invoice tracking (JSON)
├── emails/             # Email campaigns
│   ├── templates/      # Reusable email templates
│   └── campaigns/      # Active drip campaigns
├── notes/              # Daily and weekly notes
│   ├── daily/          # YYYY-MM-DD.md
│   └── weekly/         # YYYY-WW.md
└── system/             # Scripts and automation
    ├── scripts/        # The tools
    └── templates/      # Document templates
```

## Using with Claude Code

Open this folder in Claude Code and ask things like:
- "What should I focus on today?"
- "Show me unpaid invoices"
- "Publish my draft about AI tools"
- "Create an invoice for Acme Corp for $3000"
- "What's happening with Startup XYZ?"

Claude can see everything and help you manage it all.

## Philosophy

1. **Everything in one place** - No scattered tools, one folder for your whole creative life
2. **Plain text** - Markdown for writing, JSON for data. You own it all.
3. **AI-native** - Designed for Claude to read and work with
4. **Iterate** - Ralph Wiggum style. Build, fail, learn, build again.

## Credit

Inspired by [Alex Dobrenko's tweet](https://twitter.com/Dobr) about using Claude Code as HQ for your whole creative life.
