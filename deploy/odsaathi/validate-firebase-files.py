#!/usr/bin/env python3
"""Check local OdSaathi Firebase configuration without printing credentials."""

import argparse
import json
import re
import stat
from pathlib import Path


def fail(message):
    raise ValueError(message)


def read_config(path, label, private=False):
    path = path.resolve(strict=True)
    repository = Path(__file__).resolve().parents[2]
    if path.is_relative_to(repository):
        fail(f'{label} must come from outside the checkout')
    if not path.is_file():
        fail(f'{label} must be a regular file')
    if private and path.stat().st_mode & (stat.S_IRWXG | stat.S_IRWXO):
        fail(f'{label} must be owner-only')
    try:
        config = json.loads(path.read_text(encoding='utf-8'))
    except (UnicodeError, json.JSONDecodeError):
        fail(f'{label} must contain valid Firebase JSON')
    if not isinstance(config, dict):
        fail(f'{label} must contain a Firebase configuration object')
    return config


def verify_android(path, project, audience, package):
    config = read_config(path, package)
    if config.get('project_info', {}).get('project_id') != project:
        fail(f'{package} Firebase project does not match')
    for client in config.get('client', []):
        info = client.get('client_info', {})
        if info.get('android_client_info', {}).get('package_name') != package:
            continue
        accounts = client.get('oauth_client', [])
        accounts += client.get('services', {}).get('appinvite_service', {}).get('other_platform_oauth_client', [])
        if not any(entry.get('client_type') == 3 and entry.get('client_id') == audience for entry in accounts):
            fail(f'{package} is missing the selected web OAuth audience')
        return
    fail(f'{package} is missing from its Android client configuration')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', required=True)
    parser.add_argument('--audience', required=True)
    parser.add_argument('--service-account', type=Path, required=True)
    parser.add_argument('--development-client', type=Path, required=True)
    parser.add_argument('--production-client', type=Path, required=True)
    args = parser.parse_args()
    try:
        if not re.fullmatch(r'[a-z][a-z0-9-]{4,28}[a-z0-9]', args.project):
            fail('Expected a Firebase project identifier')
        if not re.fullmatch(r'[0-9]+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com', args.audience):
            fail('Expected a Google web OAuth client identifier')
        account = read_config(args.service_account, 'Service account', private=True)
        if account.get('type') != 'service_account' or account.get('project_id') != args.project:
            fail('Service account does not belong to the selected dedicated project')
        if not account.get('private_key') or not account.get('client_email'):
            fail('Service account JSON is missing key material or its principal')
        verify_android(args.development_client, args.project, args.audience, 'com.odsaathi.app.dev')
        verify_android(args.production_client, args.project, args.audience, 'com.odsaathi.app')
    except OSError:
        parser.exit(1, 'Unable to read the supplied Firebase configuration files.\n')
    except (AttributeError, TypeError):
        parser.exit(1, 'A Firebase configuration file has an unexpected structure.\n')
    except ValueError as error:
        parser.exit(1, f'{error}\n')
    print('PASS: dedicated Firebase project, private key file, both Android packages, and OAuth audience match locally.')


if __name__ == '__main__':
    main()
