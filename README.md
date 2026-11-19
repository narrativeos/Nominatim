[![Build Status](https://github.com/osm-search/Nominatim/workflows/CI%20Tests/badge.svg)](https://github.com/osm-search/Nominatim/actions?query=workflow%3A%22CI+Tests%22)

Nominatim
=========

Nominatim (from the Latin, 'by name') is a tool to search OpenStreetMap data
by name and address (geocoding) and to generate synthetic addresses of
OSM points (reverse geocoding). An instance with up-to-date data can be found
at https://nominatim.openstreetmap.org. Nominatim is also used as one of the
sources for the Search box on the OpenStreetMap home page.

Documentation
=============

The documentation of the latest development version is in the
`docs/` subdirectory. A HTML version can be found at
https://nominatim.org/release-docs/develop/ .

Installation
============

The latest stable release can be downloaded from https://nominatim.org.
There you can also find [installation instructions for the release](https://nominatim.org/release-docs/latest/admin/Installation), as well as an extensive [Troubleshooting/FAQ section](https://nominatim.org/release-docs/latest/admin/Faq/).

[Detailed installation instructions for current master](https://nominatim.org/release-docs/develop/admin/Installation)
can be found at nominatim.org as well.

A quick summary of the necessary steps:


1. Clone this git repository and download the country grid

        git clone https://github.com/osm-search/Nominatim.git
        # Note: nominatim.org may require a browser User-Agent. Use curl with -A flag if wget fails:
        # curl -L -A "Mozilla/5.0" -o Nominatim/data/country_osm_grid.sql.gz https://nominatim.org/data/country_grid.sql.gz
        wget -O Nominatim/data/country_osm_grid.sql.gz https://nominatim.org/data/country_grid.sql.gz

2. Create a Python virtualenv and install the packages:

        python3 -m venv nominatim-venv
        # On macOS, PyICU requires ICU to be in PATH and PKG_CONFIG_PATH:
        # export PATH="/opt/homebrew/opt/icu4c@78/bin:$PATH"
        # export PKG_CONFIG_PATH="/opt/homebrew/opt/icu4c@78/lib/pkgconfig:$PKG_CONFIG_PATH"
        ./nominatim-venv/bin/pip install packaging/nominatim-{api,db}

3. Configure the database (optional if using local PostgreSQL)

        By default, Nominatim connects to a local PostgreSQL database via Unix socket.
        If using an external database (e.g., Docker), you can use the setup script:

        ./utils/setup-docker-db.sh postgres yourpassword localhost 5432

        Or manually create a .env file in the project directory:

        # In nominatim-project/.env:
        NOMINATIM_DATABASE_DSN="pgsql:dbname=nominatim;host=localhost;port=5432;user=youruser;password=yourpassword"
        NOMINATIM_DATABASE_WEBUSER="www-data"
        NOMINATIM_TOKENIZER="icu"
        NOMINATIM_IMPORT_STYLE="extratags"

        Note: 
        - Nominatim uses a semicolon-separated DSN format (not URL format).
        - NOMINATIM_DATABASE_WEBUSER must exist in PostgreSQL before import.
        See docs/admin/Advanced-Installations.md for more database configuration options.

4. Create a project directory, get OSM data and import:

         mkdir nominatim-project
         cd nominatim-project
         # Optional: create .env file here for database configuration (see step 3)
         ../nominatim-venv/bin/nominatim import --osm-file <your planet file> 2>&1 | tee setup.log

         Note: If you get an error "database already exists", drop the existing database first:
         
         PGPASSWORD=your_admin_password psql -h localhost -U postgres -c "DROP DATABASE IF EXISTS nominatim;"
         
         Then re-run the import command. Replace `your_admin_password` with your PostgreSQL admin password.


5. Start the webserver:

        ./setup.sh

        From the repository root. It installs the serve dependencies (uvicorn, falcon)
        if missing and starts the server on http://127.0.0.1:8088 for the
        `nominatim-project` directory. Use `./stop.sh` to stop a background instance,
        `./setup.sh status` to check it, and `./update.sh` to pull updates and restart.

        To run the server in a Docker container built from this checkout instead,
        use `./setup.sh docker` (background; the container connects to the database
        from `nominatim-project/.env` via `host.docker.internal`). Stop it with
        `./stop.sh`; `./update.sh` rebuilds the image and restarts it.


License
=======

The Python source code is available under a GPL license version 3 or later.
The Lua configuration files for osm2pgsql are released under the
Apache License, Version 2.0. All other files are under a GPLv2 license.


Contributing
============

Contributions, bug reports and pull requests are welcome. When reporting a
bug, please use one of the
[issue templates](https://github.com/osm-search/Nominatim/issues/new/choose)
and make sure to provide all the information requested. If you are not
sure if you have really found a bug, please ask for help in the forums
first (see 'Questions' below).

For details on contributing, have a look at the
[contribution guide](CONTRIBUTING.md).


Questions and help
==================

If you have questions about search results and the OpenStreetMap data
used in the search, use the [OSM Forum](https://community.openstreetmap.org/).

For questions, community help and discussions around the software and
your own installation of Nominatim, use the
[Github discussions forum](https://github.com/osm-search/Nominatim/discussions).
