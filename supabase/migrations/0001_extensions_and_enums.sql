-- 0001_extensions_and_enums.sql
-- Al-Rif Al-Masry platform — foundations.
-- All timestamps are UTC (timestamptz). Arabic display handled by the app.

create extension if not exists pgcrypto;
create extension if not exists postgis;
create extension if not exists citext;

create schema if not exists app;

-- ---------------------------------------------------------------------------
-- Enumerations
-- ---------------------------------------------------------------------------
do $$ begin
  create type app.affiliation as enum ('consultant_office', 'owner', 'company', 'guest');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.user_role as enum (
    'super_admin',
    'contractor',
    'survey_consultant',
    'consultant_engineer',
    'owner_engineer',
    'project_supervisor',
    'guest'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.activation_status as enum ('pending', 'active', 'suspended');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.wir_status as enum (
    'DRAFT', 'SUBMITTED', 'SURVEY_REVIEW', 'CONSULTANT_REVIEW', 'DECIDED', 'WITHDRAWN'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.wir_target_type as enum ('ROAD_SEGMENT', 'BASIN', 'AREA');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.element_type as enum ('LEFT', 'RIGHT', 'CENTER', 'BOTH');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.overall_status as enum ('PENDING', 'APPROVED', 'PARTIALLY_APPROVED', 'NOT_APPROVED');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.quantity_basis as enum ('LENGTH', 'AREA', 'VOLUME', 'COUNT');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.review_stage as enum ('SURVEY', 'CONSULTANT');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.review_action as enum ('REVIEWED', 'RETURNED', 'DECIDED', 'COMMENTED');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.import_status as enum ('UPLOADED', 'PARSED', 'NEEDS_REVIEW', 'COMMITTED', 'ROLLED_BACK', 'FAILED');
exception when duplicate_object then null; end $$;

do $$ begin
  create type app.approval_request_status as enum ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------------
-- updated_at helper
-- ---------------------------------------------------------------------------
create or replace function app.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
