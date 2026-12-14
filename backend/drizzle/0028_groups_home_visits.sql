ALTER TABLE "bookings" ADD COLUMN "party_size" smallint DEFAULT 1 NOT NULL;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "home_address" text;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "home_lat" double precision;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "home_lng" double precision;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "home_fee_santim" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "services" ADD COLUMN "at_home" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_party_size_check" CHECK ("party_size" BETWEEN 1 AND 10);--> statement-breakpoint
-- A booking now holds a block of seats, seat … seat + party_size - 1. Two active bookings may
-- not share any seat at overlapping times (replaces the one-seat rule from 0016).
ALTER TABLE "bookings" DROP CONSTRAINT "bookings_no_overlap";--> statement-breakpoint
ALTER TABLE "bookings" ADD CONSTRAINT "bookings_no_overlap" EXCLUDE USING gist (
  "business_id" WITH =,
  int4range("seat", "seat" + "party_size") WITH &&,
  tstzrange("starts_at", "ends_at", '[)') WITH &&
) WHERE ("status" IN ('AWAITING_PAYMENT', 'PENDING', 'CONFIRMED', 'IN_PROGRESS'));
