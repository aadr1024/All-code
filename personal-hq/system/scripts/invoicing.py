#!/usr/bin/env python3
"""
Invoicing - Create and track invoices for client work.

Creates JSON invoices with optional markdown/HTML export.
Tracks payment status and sends reminders.
"""

import os
import json
from datetime import datetime, timedelta
from pathlib import Path
import uuid

BASE_DIR = Path(__file__).parent.parent.parent

def generate_invoice_number():
    """Generate a unique invoice number."""
    today = datetime.now()
    return f"INV-{today.strftime('%Y%m')}-{uuid.uuid4().hex[:6].upper()}"

def create_invoice(client, amount, description, due_days=30, line_items=None):
    """
    Create a new invoice.

    Args:
        client: Client name
        amount: Total amount
        description: Invoice description
        due_days: Days until due (default 30)
        line_items: Optional list of {'description': str, 'quantity': int, 'rate': float}
    """
    invoices_dir = BASE_DIR / "invoices"
    invoices_dir.mkdir(parents=True, exist_ok=True)

    invoice_number = generate_invoice_number()
    created = datetime.now()
    due_date = created + timedelta(days=due_days)

    invoice = {
        'invoice_number': invoice_number,
        'client': client,
        'amount': float(amount),
        'description': description,
        'line_items': line_items or [{'description': description, 'quantity': 1, 'rate': float(amount)}],
        'status': 'unpaid',
        'date': created.strftime('%Y-%m-%d'),
        'due_date': due_date.strftime('%Y-%m-%d'),
        'created_at': created.isoformat(),
        'paid_at': None,
        'notes': ''
    }

    # Save to invoices folder
    invoice_path = invoices_dir / f"{invoice_number}.json"
    with open(invoice_path, 'w') as f:
        json.dump(invoice, f, indent=2)

    # Also save to client folder if it exists
    client_invoices = BASE_DIR / "clients" / client.lower().replace(' ', '-') / "invoices"
    if client_invoices.parent.exists():
        client_invoices.mkdir(parents=True, exist_ok=True)
        with open(client_invoices / f"{invoice_number}.json", 'w') as f:
            json.dump(invoice, f, indent=2)

    return invoice

def mark_paid(invoice_number):
    """Mark an invoice as paid."""
    invoices_dir = BASE_DIR / "invoices"
    invoice_path = invoices_dir / f"{invoice_number}.json"

    if not invoice_path.exists():
        return {'success': False, 'error': 'Invoice not found'}

    with open(invoice_path, 'r') as f:
        invoice = json.load(f)

    invoice['status'] = 'paid'
    invoice['paid_at'] = datetime.now().isoformat()

    with open(invoice_path, 'w') as f:
        json.dump(invoice, f, indent=2)

    return {'success': True, 'invoice': invoice}

def list_invoices(status=None, client=None):
    """List invoices, optionally filtered by status or client."""
    invoices_dir = BASE_DIR / "invoices"
    invoices = []

    if not invoices_dir.exists():
        return invoices

    for invoice_file in invoices_dir.glob("*.json"):
        with open(invoice_file, 'r') as f:
            invoice = json.load(f)

        if status and invoice.get('status') != status:
            continue
        if client and invoice.get('client', '').lower() != client.lower():
            continue

        invoices.append(invoice)

    return sorted(invoices, key=lambda x: x.get('date', ''), reverse=True)

def get_unpaid_total():
    """Get total unpaid amount."""
    unpaid = list_invoices(status='unpaid')
    return sum(i.get('amount', 0) for i in unpaid)

def get_overdue_invoices():
    """Get invoices that are past due."""
    today = datetime.now().strftime('%Y-%m-%d')
    unpaid = list_invoices(status='unpaid')
    return [i for i in unpaid if i.get('due_date', '9999-99-99') < today]

def generate_invoice_markdown(invoice_number):
    """Generate a markdown version of an invoice."""
    invoices_dir = BASE_DIR / "invoices"
    invoice_path = invoices_dir / f"{invoice_number}.json"

    if not invoice_path.exists():
        return None

    with open(invoice_path, 'r') as f:
        inv = json.load(f)

    md = f"""# Invoice {inv['invoice_number']}

**Client:** {inv['client']}
**Date:** {inv['date']}
**Due Date:** {inv['due_date']}
**Status:** {inv['status'].upper()}

---

## Description

{inv['description']}

## Line Items

| Description | Qty | Rate | Amount |
|------------|-----|------|--------|
"""

    for item in inv.get('line_items', []):
        amount = item.get('quantity', 1) * item.get('rate', 0)
        md += f"| {item['description']} | {item.get('quantity', 1)} | ${item.get('rate', 0):,.2f} | ${amount:,.2f} |\n"

    md += f"""
---

## Total: ${inv['amount']:,.2f}

---

*Thank you for your business!*
"""
    return md

def summary_report():
    """Generate a summary of all invoices."""
    all_invoices = list_invoices()
    unpaid = [i for i in all_invoices if i['status'] == 'unpaid']
    paid = [i for i in all_invoices if i['status'] == 'paid']
    overdue = get_overdue_invoices()

    report = {
        'total_invoices': len(all_invoices),
        'unpaid_count': len(unpaid),
        'unpaid_total': sum(i['amount'] for i in unpaid),
        'paid_count': len(paid),
        'paid_total': sum(i['amount'] for i in paid),
        'overdue_count': len(overdue),
        'overdue_total': sum(i['amount'] for i in overdue),
        'by_client': {}
    }

    for inv in all_invoices:
        client = inv['client']
        if client not in report['by_client']:
            report['by_client'][client] = {'paid': 0, 'unpaid': 0}
        report['by_client'][client][inv['status']] += inv['amount']

    return report

if __name__ == "__main__":
    import sys

    if len(sys.argv) < 2:
        print("Usage:")
        print("  invoicing.py create CLIENT AMOUNT DESCRIPTION")
        print("  invoicing.py list [unpaid|paid]")
        print("  invoicing.py paid INVOICE_NUMBER")
        print("  invoicing.py view INVOICE_NUMBER")
        print("  invoicing.py summary")
        print("  invoicing.py overdue")
        sys.exit(1)

    cmd = sys.argv[1]

    if cmd == "create":
        if len(sys.argv) < 5:
            print("Usage: invoicing.py create CLIENT AMOUNT DESCRIPTION")
            sys.exit(1)
        inv = create_invoice(sys.argv[2], float(sys.argv[3]), ' '.join(sys.argv[4:]))
        print(f"Created invoice: {inv['invoice_number']}")
        print(f"  Client: {inv['client']}")
        print(f"  Amount: ${inv['amount']:,.2f}")
        print(f"  Due: {inv['due_date']}")

    elif cmd == "list":
        status = sys.argv[2] if len(sys.argv) > 2 else None
        invoices = list_invoices(status=status)
        print(f"Found {len(invoices)} invoices:\n")
        for inv in invoices:
            status_mark = "[PAID]" if inv['status'] == 'paid' else "[UNPAID]"
            print(f"  {status_mark} {inv['invoice_number']} - {inv['client']}: ${inv['amount']:,.2f} (due {inv['due_date']})")

    elif cmd == "paid":
        if len(sys.argv) < 3:
            print("Please specify invoice number")
            sys.exit(1)
        result = mark_paid(sys.argv[2])
        if result['success']:
            print(f"Marked {sys.argv[2]} as paid!")
        else:
            print(f"Error: {result['error']}")

    elif cmd == "view":
        if len(sys.argv) < 3:
            print("Please specify invoice number")
            sys.exit(1)
        md = generate_invoice_markdown(sys.argv[2])
        if md:
            print(md)
        else:
            print("Invoice not found")

    elif cmd == "summary":
        report = summary_report()
        print("Invoice Summary")
        print("=" * 40)
        print(f"Total invoices: {report['total_invoices']}")
        print(f"Unpaid: {report['unpaid_count']} (${report['unpaid_total']:,.2f})")
        print(f"Paid: {report['paid_count']} (${report['paid_total']:,.2f})")
        print(f"Overdue: {report['overdue_count']} (${report['overdue_total']:,.2f})")
        print("\nBy Client:")
        for client, totals in report['by_client'].items():
            print(f"  {client}: paid=${totals['paid']:,.2f}, unpaid=${totals['unpaid']:,.2f}")

    elif cmd == "overdue":
        overdue = get_overdue_invoices()
        if overdue:
            print(f"Found {len(overdue)} overdue invoices:\n")
            for inv in overdue:
                days_over = (datetime.now() - datetime.strptime(inv['due_date'], '%Y-%m-%d')).days
                print(f"  [!] {inv['invoice_number']} - {inv['client']}: ${inv['amount']:,.2f} ({days_over} days overdue)")
        else:
            print("No overdue invoices!")
