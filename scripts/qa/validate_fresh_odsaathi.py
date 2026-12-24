#!/usr/bin/env python3
"""Validate a clean OdSaathi bootstrap after a pinned replay in a disposable container."""

import argparse
import secrets
import subprocess
from pathlib import Path

from replay_migrations_091_qa import BASELINE_HASH, DATABASE, Refusal, inspect_qa, load_inputs


TARGET = 'odsaathi'
SUPPORT = Path(__file__).with_name('fresh-bootstrap')
REFERENCE_TABLES = {
    'categories': 28,
    'platform_catalog_categories': 2,
    'service_categories': 24,
    'specializations': 15,
    'transport_vehicle_categories': 12,
    'platform_districts': 2,
    'platform_delivery_localities': 5,
    'rider_document_requirements': 3,
    'search_aliases': 37,
    'recommendation_settings': 1,
    'transport_policies': 1,
    'financial_accounts': 23,
    'financial_feature_config': 1,
}


def command(container, operation, data=None):
    result = subprocess.run(
        ['docker', 'exec', '-i', container, *operation], input=data,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    if result.returncode:
        raise Refusal(f'{operation[0]} failed while validating the isolated bootstrap')
    return result.stdout


def sql(container, database, statement):
    return command(container, [
        'psql', '-XqAt', '-v', 'ON_ERROR_STOP=1', '-U', 'postgres', '-d', database,
    ], statement)


def verify_replay(container):
    receipt = sql(container, DATABASE, b'''
        SELECT replay_sha256 FROM abashyaka_qa_replay_audit.receipts
        WHERE version = 'complete';
    ''')
    if receipt.decode().strip() != BASELINE_HASH:
        raise Refusal('The disposable replay lacks the current completion receipt')
    existing = sql(container, DATABASE, b'''
        SELECT EXISTS (SELECT FROM pg_database WHERE datname = 'odsaathi')
            OR EXISTS (SELECT FROM pg_roles WHERE rolname = 'odsaathi_app');
    ''')
    if existing.strip() != b'f':
        raise Refusal('Create a fresh disposable replay before running this validation')


def restore_schema(container):
    schema = command(container, [
        'pg_dump', '-U', 'postgres', '--schema-only',
        '--exclude-schema=abashyaka_qa_replay_audit', DATABASE,
    ])
    command(container, ['createdb', '-U', 'postgres', '--template=template0', TARGET])
    sql(container, TARGET, schema)


def copy_reference(container):
    copies = [b'BEGIN;\n']
    for table in REFERENCE_TABLES:
        # The fixed table names come exclusively from the reviewed reference list.
        csv = sql(container, DATABASE, f'COPY public.{table} TO STDOUT WITH CSV;'.encode())
        copies.extend([f'COPY public.{table} FROM STDIN WITH CSV;\n'.encode(), csv, b'\\.\n'])
    copies.append(b'''
        UPDATE public.categories SET name='Fashion' WHERE slug='fashion';
        UPDATE public.platform_delivery_localities
            SET launch_status='inactive', customer_registration_enabled=false,
                delivery_enabled=false, is_active=false;
        UPDATE public.transport_policies SET booking_enabled=false;
        COMMIT;
    ''')
    sql(container, TARGET, b''.join(copies))


def validate_contents(container):
    # Check every application table, so newly seeded tables cannot go unnoticed.
    rows = sql(container, TARGET, rb'''
        SELECT format('SELECT %L,count(*) FROM public.%I HAVING count(*) > 0',
                      tablename,tablename)
        FROM pg_catalog.pg_tables WHERE schemaname='public' AND tablename<>'spatial_ref_sys'
        ORDER BY tablename
        \gexec
    ''')
    actual = {}
    for row in rows.decode().splitlines():
        table, count = row.rsplit('|', 1)
        actual[table] = int(count)
    if actual != REFERENCE_TABLES:
        raise Refusal(f'Unexpected initialized tables or reference counts: {actual}')
    return actual


def validate_runtime_role(container):
    password = secrets.token_hex(32)
    sql(container, TARGET, (
        "CREATE ROLE odsaathi_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE "
        "NOREPLICATION NOBYPASSRLS PASSWORD '" + password + "';"
    ).encode())
    sql(container, TARGET, (SUPPORT / 'runtime-grants.sql').read_bytes())

    # Seed a disposable admin in a transaction and verify that its only role is admin.
    owner = sql(container, TARGET, (SUPPORT / 'verify-owner.sql').read_bytes())

    # Supply the password over stdin to the container's local TCP client.
    # Neither the command line nor the output includes the password.
    verify = (SUPPORT / 'verify-runtime.sql').read_bytes()
    runtime = command(container, [
        'sh', '-c', 'IFS= read -r PGPASSWORD; export PGPASSWORD; '
        'exec psql -XqAt -h 127.0.0.1 -v ON_ERROR_STOP=1 -U odsaathi_app -d odsaathi',
    ], password.encode() + b'\n' + verify)
    return owner + runtime


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--container', required=True, help='Disposable pinned replay container')
    args = parser.parse_args()
    try:
        load_inputs()
        container = inspect_qa(args.container)
        verify_replay(container)
        restore_schema(container)
        copy_reference(container)
        contents = validate_contents(container)
        result = validate_runtime_role(container)
        validate_contents(container)
    except (Refusal, OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        parser.exit(1, f'Fresh bootstrap refused: {error}\n')

    for table, count in contents.items():
        print(f'{table}: {count}')
    print(result.decode().strip())
    print('PASS: fresh isolated schema, allowlisted reference rows, and empty transactional tables.')


if __name__ == '__main__':
    main()
