# BW HANA SQL Toolkits

A collection of SQL, regex, and editor utilities for SAP BW on SAP HANA environments.
The repository includes technical inspection queries for BW process chains and
transport objects, a PowerShell filename utility, and a prepared Notepad++
configuration for SQL/CDS editing.

## Repository contents

| Path | Description |
| --- | --- |
| [`TechnicalQueries/`](./TechnicalQueries/) | SAP HANA SQLScript procedures and diagnostic queries for BW metadata and process-chain analysis |
| [`Powershell/`](./Powershell/) | PowerShell utilities |
| [`Regex/`](./Regex/) | SQL keyword regex definitions |
| [`Apps/Notepad++ with black theme and cds view/`](./Apps/Notepad++%20with%20black%20theme%20and%20cds%20view/) | Bundled Windows Notepad++ application, plugins, configuration, and editor themes |

## Technical SQL queries

The SQL scripts query SAP system tables, so they require access to a SAP HANA
database containing the relevant BW metadata views and tables.

| File | Purpose |
| --- | --- |
| [`get_chain_target_logs.sql`](./TechnicalQueries/get_chain_target_logs.sql) | Retrieves process-chain process logs and associated targets, HCPR objects, environments, and durations |
| [`get_nb_rec_from_infoarea.sql`](./TechnicalQueries/get_nb_rec_from_infoarea.sql) | Counts active ADSO records for all ADSOs assigned to an InfoArea |
| [`get_process_chain_hierarchy.sql`](./TechnicalQueries/get_process_chain_hierarchy.sql) | Explores a process-chain hierarchy up to four levels |
| [`get_query_element_from_tr.sql`](./TechnicalQueries/get_query_element_from_tr.sql) | Maps query elements from a transport request to their text metadata |
| [`get_target_from_process_chain.sql`](./TechnicalQueries/get_target_from_process_chain.sql) | Lists process-chain targets and their DTP/ADSO target characteristics |

### Using the SQL scripts

1. Open a script in SAP HANA Studio, HANA Cockpit, HANA DB Explorer, or another
   HANA-compatible SQL client.
2. Replace the example procedure parameters in the `CALL` statement.
3. Review and, when necessary, adjust the `SAPHANADB` schema qualification for
   the target system.
4. Execute the procedure or query against a non-production system first.

Example parameter placeholders from the scripts include process-chain IDs,
transport request numbers, InfoArea names, and date values in `YYYYMMDD`
format.

> [!WARNING]
> These scripts are environment-specific. Table and view availability,
> authorization, schema names, object naming, and BW configuration may differ
> between systems. Some example calls contain angle-bracket placeholders or
> organization-specific identifiers and must be changed before use.

## PowerShell utility

### Lowercase

[`Lowercase.ps1`](./Powershell/Lowercase.ps1) renames files under a directory so
their names use lowercase characters. It supports recursive processing, preview
mode, collision detection, and restoration if renaming fails.

Run it from PowerShell:

```powershell
# Preview top-level file renames
.\Powershell\Lowercase.ps1 -Path "C:\MyFolder" -WhatIf

# Rename top-level files
.\Powershell\Lowercase.ps1 -Path "C:\MyFolder"

# Include subdirectories
.\Powershell\Lowercase.ps1 -Path "C:\MyFolder" -Recurse
```

If execution policy prevents the script from running, use an appropriately
approved PowerShell policy or launch only after reviewing the script locally.

## SQL regex

[`SQL_REGEX.txt`](./Regex/SQL_REGEX.txt) contains a regular expression with
SQL keywords for editor syntax highlighting or search. Import or adapt it to
the regex flavor supported by the target editor.

## Notepad++ setup

The `Apps/Notepad++ with black theme and cds view` directory contains a
Notepad++ installation, configuration files, plugins, themes, and editor
resources for Windows.

This is an application bundle rather than source code. On Windows, the existing
`NOTEPAD+++.exe` entry point can be used directly from the directory, while
portable plugins and XML configuration are already stored under the same
folder.

## Prerequisites

- SAP HANA or SAP BW access for the SQL scripts
- Appropriate read permissions for the BW metadata tables and views
- PowerShell 5.1 or newer for `Lowercase.ps1`
- Windows for the bundled Notepad++ application

## Contributing

Contributions are welcome:

1. Keep organization-specific system values and credentials out of scripts.
2. Replace real object names and IDs with clearly marked placeholders.
3. Note the SAP HANA/BW versions and features required by a new query.
4. Preserve the existing directory structure:
   - SQL scripts: `TechnicalQueries/`
   - PowerShell: `Powershell/`
   - Editor regex/resources: `Regex/`
