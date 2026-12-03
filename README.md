# BW HANA SQL Toolkits

A practical toolkit for SAP BW and SAP HANA administration, development, and
analysis. The repository collects reusable SQLScript procedures and queries,
data-conversion utilities, editor resources, and a portable Notepad++ setup.

Its primary purpose is to help developers and administrators inspect SAP BW
metadata, analyze process chains and transport requests, generate HANA objects,
convert SAP documentation exports, and work more efficiently in SQL-oriented
editors.

## Repository structure

```text
BW-HANA-sql-toolkits/
├── TechnicalQueries/
│   ├── sap bw/
│   │   ├── architecture/
│   │   ├── process chains/
│   │   └── transport requests/
│   └── sap hana/
├── Python/
├── Powershell/
├── Regex/
└── Apps/
    └── Notepad++ with black theme and cds view/
```

### TechnicalQueries

The SQL toolkit is organized by SAP platform and functional area. SAP BW scripts
cover architecture, process chains, and transport requests. SAP HANA scripts
cover object metadata, table generation, script generation, and DSO-related
inspection. These scripts typically read SAP system metadata and may require
schema-specific adjustments.

### Python

Contains notebook utilities for transforming SAP outputs into formats suitable
for reporting or further processing.

### Powershell

Contains Windows automation utilities for file and workspace maintenance.

### Regex

Contains reusable regular expressions for SQL keyword recognition and editor
configuration.

### Apps

Contains a portable, preconfigured Notepad++ installation with plugins, themes,
autocompletion data, and customization for SQL/CDS-oriented work.

## Main functions

- Inspect SAP BW and SAP HANA metadata.
- Navigate process-chain structures and identify process-chain targets and logs.
- Trace BW objects through InfoAreas and transport requests.
- Generate SAP HANA SQL, DDL, and supporting inspection results.
- Convert exported SAP BEx HTML documentation into a structured JSON tree.
- Automate Windows filename normalization.
- Provide SQL editing aids and a ready-to-use editor environment.

## Typical usage

### SAP HANA and SAP BW queries

Open a SQL script in a HANA-compatible client, review the procedure parameters
and sample `CALL` statements, and replace placeholders with values from the
target system. Schema names, SAP system tables, object names, permissions, and
available metadata views can differ between environments.

Test scripts and procedures on a development or test system before using them
against production data.

### Python notebooks

Open the notebooks in Jupyter or a compatible notebook environment. Update any
local source paths and export destinations, then run the cells to transform the
SAP input files.

### PowerShell utilities

Run the utilities from PowerShell after reviewing their parameters. Destructive
or renaming operations should be tested with a preview mode or on a copy of the
data when the utility supports it.

### Editor resources

Use the Notepad++ bundle on Windows to retain the repository's configured editor
themes, plugins, syntax resources, and workspace settings. The regex resource
can be imported or adapted to the syntax or search feature supported by the
editor.

## Prerequisites

- SAP HANA or SAP BW access for the technical SQL resources.
- Permissions to read the relevant SAP metadata tables and views.
- A HANA-compatible SQL client for running and maintaining SQLScript files.
- Python and Jupyter for notebook utilities.
- PowerShell for Windows automation scripts.
- Windows for the bundled Notepad++ application.

## Environment considerations

This repository contains examples and utilities that may include system-specific
paths, schemas, object names, or placeholders. Before execution:

- Replace organization-specific values and placeholders.
- Confirm SAP HANA, SAP BW, and metadata object compatibility.
- Remove or avoid credentials and confidential system information.
- Review SQL and renaming operations before applying them to live data.
- Keep environment-specific examples separate from reusable logic.

## Contributing

Keep additions reusable and clearly categorized. Place SAP queries under
`TechnicalQueries`, automation under `Powershell`, conversion work under
`Python`, editor patterns under `Regex`, and preconfigured editor applications
under `Apps`. Document required SAP versions, permissions, and dependencies at
the repository level rather than listing implementation details for every file.
