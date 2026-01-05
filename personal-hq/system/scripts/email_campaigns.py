#!/usr/bin/env python3
"""
Email Drip Campaigns - Manage automated email sequences.

Create campaigns, add subscribers, and track their progress through sequences.
Integrates with email templates for consistent messaging.
"""

import os
import json
from datetime import datetime, timedelta
from pathlib import Path
import uuid

BASE_DIR = Path(__file__).parent.parent.parent

def load_campaign(campaign_name):
    """Load a campaign by name."""
    campaigns_dir = BASE_DIR / "emails" / "campaigns"
    campaign_file = campaigns_dir / f"{campaign_name}.json"

    if not campaign_file.exists():
        return None

    with open(campaign_file, 'r') as f:
        return json.load(f)

def save_campaign(campaign):
    """Save a campaign to disk."""
    campaigns_dir = BASE_DIR / "emails" / "campaigns"
    campaigns_dir.mkdir(parents=True, exist_ok=True)

    campaign_file = campaigns_dir / f"{campaign['name']}.json"
    with open(campaign_file, 'w') as f:
        json.dump(campaign, f, indent=2)

def create_campaign(name, description, emails):
    """
    Create a new email campaign.

    Args:
        name: Campaign name (url-friendly)
        description: What this campaign is about
        emails: List of email definitions:
            [
                {'day': 0, 'subject': '...', 'template': 'welcome.md'},
                {'day': 3, 'subject': '...', 'template': 'day3.md'},
                ...
            ]
    """
    campaign = {
        'name': name,
        'description': description,
        'created_at': datetime.now().isoformat(),
        'status': 'active',
        'emails': emails,
        'subscribers': []
    }

    save_campaign(campaign)
    return campaign

def add_subscriber(campaign_name, email, name=None, metadata=None):
    """Add a subscriber to a campaign."""
    campaign = load_campaign(campaign_name)
    if not campaign:
        return {'success': False, 'error': 'Campaign not found'}

    # Check if already subscribed
    for sub in campaign['subscribers']:
        if sub['email'] == email:
            return {'success': False, 'error': 'Already subscribed'}

    subscriber = {
        'id': uuid.uuid4().hex[:8],
        'email': email,
        'name': name,
        'metadata': metadata or {},
        'subscribed_at': datetime.now().isoformat(),
        'current_step': 0,
        'last_email_sent': None,
        'status': 'active',
        'email_history': []
    }

    campaign['subscribers'].append(subscriber)
    save_campaign(campaign)

    return {'success': True, 'subscriber': subscriber}

def unsubscribe(campaign_name, email):
    """Unsubscribe someone from a campaign."""
    campaign = load_campaign(campaign_name)
    if not campaign:
        return {'success': False, 'error': 'Campaign not found'}

    for sub in campaign['subscribers']:
        if sub['email'] == email:
            sub['status'] = 'unsubscribed'
            sub['unsubscribed_at'] = datetime.now().isoformat()
            save_campaign(campaign)
            return {'success': True}

    return {'success': False, 'error': 'Subscriber not found'}

def get_emails_to_send(campaign_name):
    """
    Get list of emails that should be sent now.

    Returns list of {'subscriber': {...}, 'email': {...}} dicts
    """
    campaign = load_campaign(campaign_name)
    if not campaign:
        return []

    to_send = []
    now = datetime.now()

    for subscriber in campaign['subscribers']:
        if subscriber['status'] != 'active':
            continue

        subscribed_at = datetime.fromisoformat(subscriber['subscribed_at'])
        days_since_signup = (now - subscribed_at).days

        # Find the next email they should receive
        current_step = subscriber['current_step']
        if current_step >= len(campaign['emails']):
            continue  # Completed sequence

        next_email = campaign['emails'][current_step]

        if days_since_signup >= next_email['day']:
            to_send.append({
                'subscriber': subscriber,
                'email': next_email,
                'campaign': campaign_name
            })

    return to_send

def mark_email_sent(campaign_name, subscriber_email, email_index):
    """Mark an email as sent to a subscriber."""
    campaign = load_campaign(campaign_name)
    if not campaign:
        return {'success': False, 'error': 'Campaign not found'}

    for sub in campaign['subscribers']:
        if sub['email'] == subscriber_email:
            sub['current_step'] = email_index + 1
            sub['last_email_sent'] = datetime.now().isoformat()
            sub['email_history'].append({
                'email_index': email_index,
                'sent_at': datetime.now().isoformat()
            })
            save_campaign(campaign)
            return {'success': True}

    return {'success': False, 'error': 'Subscriber not found'}

def list_campaigns():
    """List all campaigns."""
    campaigns_dir = BASE_DIR / "emails" / "campaigns"
    campaigns = []

    if not campaigns_dir.exists():
        return campaigns

    for campaign_file in campaigns_dir.glob("*.json"):
        with open(campaign_file, 'r') as f:
            campaign = json.load(f)
            campaigns.append({
                'name': campaign['name'],
                'description': campaign['description'],
                'status': campaign['status'],
                'subscriber_count': len(campaign['subscribers']),
                'email_count': len(campaign['emails'])
            })

    return campaigns

def campaign_stats(campaign_name):
    """Get detailed stats for a campaign."""
    campaign = load_campaign(campaign_name)
    if not campaign:
        return None

    active = [s for s in campaign['subscribers'] if s['status'] == 'active']
    unsubscribed = [s for s in campaign['subscribers'] if s['status'] == 'unsubscribed']
    completed = [s for s in active if s['current_step'] >= len(campaign['emails'])]

    # Stats by email step
    step_stats = []
    for i, email in enumerate(campaign['emails']):
        received = sum(1 for s in campaign['subscribers'] if s['current_step'] > i)
        step_stats.append({
            'step': i,
            'day': email['day'],
            'subject': email['subject'],
            'sent_count': received
        })

    return {
        'name': campaign['name'],
        'total_subscribers': len(campaign['subscribers']),
        'active': len(active),
        'unsubscribed': len(unsubscribed),
        'completed': len(completed),
        'emails': step_stats
    }

def load_template(template_name):
    """Load an email template."""
    templates_dir = BASE_DIR / "emails" / "templates"
    template_path = templates_dir / template_name

    if not template_path.exists():
        return None

    with open(template_path, 'r') as f:
        return f.read()

def render_email(template_content, subscriber, campaign):
    """Simple template rendering with subscriber data."""
    content = template_content
    content = content.replace('{{name}}', subscriber.get('name', 'there'))
    content = content.replace('{{email}}', subscriber.get('email', ''))

    # Replace any custom metadata fields
    for key, value in subscriber.get('metadata', {}).items():
        content = content.replace(f'{{{{{key}}}}}', str(value))

    return content

if __name__ == "__main__":
    import sys

    if len(sys.argv) < 2:
        print("Usage:")
        print("  email_campaigns.py list                    - List all campaigns")
        print("  email_campaigns.py create NAME DESC        - Create a campaign")
        print("  email_campaigns.py add CAMPAIGN EMAIL      - Add subscriber")
        print("  email_campaigns.py stats CAMPAIGN          - Show campaign stats")
        print("  email_campaigns.py pending CAMPAIGN        - Show pending emails")
        print("  email_campaigns.py unsubscribe CAMPAIGN EMAIL")
        sys.exit(1)

    cmd = sys.argv[1]

    if cmd == "list":
        campaigns = list_campaigns()
        if campaigns:
            print(f"Found {len(campaigns)} campaigns:\n")
            for c in campaigns:
                print(f"  [{c['status'].upper()}] {c['name']}")
                print(f"      {c['description']}")
                print(f"      {c['subscriber_count']} subscribers, {c['email_count']} emails")
                print()
        else:
            print("No campaigns found. Create one with:")
            print("  email_campaigns.py create my-campaign 'Description'")

    elif cmd == "create":
        if len(sys.argv) < 4:
            print("Usage: email_campaigns.py create NAME DESCRIPTION")
            sys.exit(1)

        # Create with a basic welcome sequence
        emails = [
            {'day': 0, 'subject': 'Welcome!', 'template': 'welcome.md'},
            {'day': 3, 'subject': 'Quick tip for you', 'template': 'day3.md'},
            {'day': 7, 'subject': 'Checking in', 'template': 'day7.md'},
        ]
        campaign = create_campaign(sys.argv[2], ' '.join(sys.argv[3:]), emails)
        print(f"Created campaign: {campaign['name']}")
        print("Add emails by editing: emails/campaigns/{name}.json")

    elif cmd == "add":
        if len(sys.argv) < 4:
            print("Usage: email_campaigns.py add CAMPAIGN EMAIL [NAME]")
            sys.exit(1)
        name = sys.argv[4] if len(sys.argv) > 4 else None
        result = add_subscriber(sys.argv[2], sys.argv[3], name)
        if result['success']:
            print(f"Added {sys.argv[3]} to {sys.argv[2]}")
        else:
            print(f"Error: {result['error']}")

    elif cmd == "stats":
        if len(sys.argv) < 3:
            print("Usage: email_campaigns.py stats CAMPAIGN")
            sys.exit(1)
        stats = campaign_stats(sys.argv[2])
        if stats:
            print(f"Campaign: {stats['name']}")
            print(f"  Total subscribers: {stats['total_subscribers']}")
            print(f"  Active: {stats['active']}")
            print(f"  Completed sequence: {stats['completed']}")
            print(f"  Unsubscribed: {stats['unsubscribed']}")
            print("\n  Email sequence:")
            for step in stats['emails']:
                print(f"    Day {step['day']}: \"{step['subject']}\" - {step['sent_count']} sent")
        else:
            print("Campaign not found")

    elif cmd == "pending":
        if len(sys.argv) < 3:
            print("Usage: email_campaigns.py pending CAMPAIGN")
            sys.exit(1)
        pending = get_emails_to_send(sys.argv[2])
        if pending:
            print(f"Emails to send for {sys.argv[2]}:\n")
            for item in pending:
                print(f"  To: {item['subscriber']['email']}")
                print(f"      Subject: {item['email']['subject']}")
                print()
        else:
            print("No emails pending")

    elif cmd == "unsubscribe":
        if len(sys.argv) < 4:
            print("Usage: email_campaigns.py unsubscribe CAMPAIGN EMAIL")
            sys.exit(1)
        result = unsubscribe(sys.argv[2], sys.argv[3])
        if result['success']:
            print(f"Unsubscribed {sys.argv[3]} from {sys.argv[2]}")
        else:
            print(f"Error: {result['error']}")
