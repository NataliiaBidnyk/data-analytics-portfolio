-- Setup: catalog, schemas and volume for the Olist project

-- Catalog for the project
CREATE CATALOG IF NOT EXISTS olist;

-- Schema for the raw files, and schema for the pipeline tables
CREATE SCHEMA IF NOT EXISTS olist.bronze;
CREATE SCHEMA IF NOT EXISTS olist.olist_layers;

-- Volume for the raw CSV files (one subfolder per table, e.g. raw_files/orders)
CREATE VOLUME IF NOT EXISTS olist.bronze.raw_files;

-- Check the uploaded files
LIST '/Volumes/olist/bronze/raw_files';
