ALTER TABLE "bookings" ADD COLUMN "seat" smallint DEFAULT 1 NOT NULL;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "capacity" smallint DEFAULT 1 NOT NULL;--> statement-breakpoint
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_seat_check" CHECK ("bookings"."seat" >= 1);--> statement-breakpoint
ALTER TABLE "businesses" ADD CONSTRAINT "businesses_capacity_check" CHECK ("businesses"."capacity" between 1 and 50);--> statement-breakpoint
-- No two active bookings may overlap in the same chair. Before, the rule was per business (one chair).
ALTER TABLE "bookings" DROP CONSTRAINT "bookings_no_overlap";--> statement-breakpoint
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_no_overlap" EXCLUDE USING gist (
  "business_id" WITH =,
  "seat" WITH =,
  tstzrange("starts_at", "ends_at", '[)') WITH &&
) WHERE ("status" IN ('PENDING', 'CONFIRMED', 'IN_PROGRESS'));
