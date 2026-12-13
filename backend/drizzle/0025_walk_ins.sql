CREATE TYPE "public"."booking_source" AS ENUM('ONLINE', 'WALK_IN');--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "source" "booking_source" DEFAULT 'ONLINE' NOT NULL;