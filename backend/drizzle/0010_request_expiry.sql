ALTER TYPE "public"."booking_status" ADD VALUE 'DECLINED';--> statement-breakpoint
ALTER TYPE "public"."booking_status" ADD VALUE 'EXPIRED';--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "respond_by" timestamp with time zone;--> statement-breakpoint
CREATE INDEX "bookings_pending_respond_by_idx" ON "bookings" USING btree ("respond_by") WHERE "bookings"."status" = 'PENDING';--> statement-breakpoint
-- Requests made before this change get the same rule: 24 hours after they were made, or the start time if sooner.
UPDATE "bookings" SET "respond_by" = least("created_at" + interval '24 hours', "starts_at") WHERE "status" = 'PENDING';
