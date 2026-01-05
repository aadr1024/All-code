# Personal HQ - Your Creative Command Center

This is your personal headquarters. Everything about your creative life, writing, projects, and client work lives here. Claude can see and work with all of it.

## Directory Structure

```
personal-hq/
├── writing/           # All your writing
│   ├── drafts/        # Work in progress
│   ├── published/     # Ready to go live
│   └── ideas/         # Seeds and sparks
├── clients/           # Client folders (one per client)
├── projects/          # Personal projects
├── invoices/          # Invoice tracking
├── emails/            # Email campaigns
│   ├── templates/     # Reusable email templates
│   └── campaigns/     # Active drip campaigns
├── notes/             # Daily and weekly notes
│   ├── daily/         # Daily logs
│   └── weekly/        # Weekly reviews
└── system/            # Scripts and automation
    ├── scripts/       # Python/bash automation
    └── templates/     # Document templates
```

## Commands You Can Ask Claude

### Chief of Staff Mode
"What should I focus on today?" - Claude will scan your notes, clients, and projects to give you priorities.

### Blog Publishing
"Publish [draft-name] to blog" - Moves from drafts/ to published/ with metadata.

### Invoicing
"Create invoice for [client] for [amount]" - Generates invoice from template.
"Show unpaid invoices" - Lists outstanding invoices.

### Email Campaigns
"Start drip campaign [name] for [list]" - Sets up automated email sequence.
"Show campaign status" - Shows where subscribers are in each funnel.

## How to Use This System

1. **Daily**: Add notes to `notes/daily/YYYY-MM-DD.md`
2. **Weekly**: Review and create `notes/weekly/YYYY-WW.md`
3. **Clients**: Each client gets a folder in `clients/[client-name]/`
4. **Writing**: Start in `ideas/`, move to `drafts/`, then `published/`

## Client Folder Structure

Each client folder should have:
```
clients/[client-name]/
├── README.md          # Client overview, contact, rates
├── notes/             # Meeting notes, conversations
├── deliverables/      # What you've made for them
├── invoices/          # Client-specific invoices
└── todos.md           # Outstanding tasks for this client
```
