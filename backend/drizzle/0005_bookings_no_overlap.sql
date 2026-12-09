-- No two bookings that hold a slot (PENDING, CONFIRMED, IN_PROGRESS) may overlap at one business.
-- The database decides, so two people tapping the same slot at the same moment can't both win.
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_no_overlap" EXCLUDE USING gist (
  "business_id" WITH =,
  tstzrange("starts_at", "ends_at", '[)') WITH &&
) WHERE ("status" IN ('PENDING', 'CONFIRMED', 'IN_PROGRESS'));
