# WIR PDF Generation - Phase 6

## Overview
Server-side PDF generation for Work Inspection Reports (WIR) using Dart/Isolate or Python script called from Edge Function.

## Architecture
- **PDF Generator**: Python script (`pdf_generator.py`) using ReportLab
- **Edge Function**: `supabase/functions/pdf_generation/pdf_gen_func.py` - HTTP endpoint
- **Database**: `pdf_versions` table stores SHA-256 hash and version info
- **QR Token**: UUID generated per PDF
- **Arabic RTL**: Shaping via Unicode isolate markers (FSI/PDI)

## PDF Template Structure
1. **Header**: Office header + contractor logo/name + project title + Req. No + date/time
2. **Work Block**: Road No, Element, Layer Depth, From/To stations, Length, Inspection Description
3. **Comments**: Survey Consultant, General Consultant
4. **Approval Status**: Per segment code(s)
5. **Q.C/Q.A/Signatories**: Names and roles
6. **Soil-Test + Station-Sheet Summary**: Parameters and data
7. **Attempt Number**: If resubmission (attempt_no > 1)

## Key Features
- Versioned PDFs with SHA-256 hash in `pdf_versions` table
- Arabic RTL shaping for Arabic text display
- QR token generation for document verification
- Resubmission support with attempt numbering
- Segment coverage validation displayed

## API Endpoint
POST `/functions/pdf_generation/pdf_gen_func`
- Body: `{wir_id, version_no?, attempt_no?, include_soil_test?, include_station_sheet?}`
- Response: `{pdf_url, sha256, version_no, qr_token, attempt_no}`

## Database Tables
- `pdf_versions`: Stores PDF version records with SHA-256 hashes
- `wir_segments`: Segment decision data
- `station_sheet_rows`: Station sheet measurement data
- `soil_tests`: Soil test calculation results

## Development
- Python 3.12+
- ReportLab for PDF generation
- qrcode for QR code generation
- Supabase Edge Functions for deployment