ALTER TABLE "bookings" ADD COLUMN "remind_24h_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "bookings" ADD COLUMN "remind_2h_at" timestamp with time zone;--> statement-breakpoint
CREATE INDEX "bookings_remind_24h_idx" ON "bookings" USING btree ("remind_24h_at") WHERE "bookings"."remind_24h_at" is not null;--> statement-breakpoint
CREATE INDEX "bookings_remind_2h_idx" ON "bookings" USING btree ("remind_2h_at") WHERE "bookings"."remind_2h_at" is not null;