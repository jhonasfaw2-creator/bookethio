ALTER TABLE "payments" DROP CONSTRAINT "payments_amount_check";--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "payout_bank_slug" text;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "payout_bank_name" text;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "payout_account_number" text;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "payout_account_name" text;--> statement-breakpoint
ALTER TABLE "businesses" ADD COLUMN "chapa_subaccount_ref" text;--> statement-breakpoint
ALTER TABLE "payments" ADD COLUMN "split_santim" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "refunds" ADD COLUMN "sent_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "payments" ADD CONSTRAINT "payments_amount_check" CHECK ("payments"."amount_santim" > 0 and "payments"."platform_fee_santim" between 0 and "payments"."amount_santim" and "payments"."split_santim" between 0 and "payments"."amount_santim" - "payments"."platform_fee_santim");