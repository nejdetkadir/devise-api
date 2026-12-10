# frozen_string_literal: true

module Devise
  module Api
    # Deletes token rows that can never be used again. Nothing else removes them (only destroying the owner does),
    # so schedule `Devise::Api::Token.prune!` or `rake devise_api:tokens:prune` (e.g. daily).
    #
    # A row is dead once both its access token and its refresh token (when it has one) are past their lifetimes.
    # Revoked rows are kept until then on purpose: refresh-token reuse detection looks them up.
    module TokenPruning
      extend ActiveSupport::Concern

      class_methods do
        # Returns the number of deleted rows. Lifetimes are evaluated per row (expires_in and
        # refresh_token_expires_in snapshots, falling back to the config for pre-1.0 rows), and owners for whom an
        # expires_in_infinite proc returns true are skipped.
        def prune!(now: Time.current, batch_size: 1_000)
          deleted = 0
          prune_candidates(now).preload(:resource_owner).in_batches(of: batch_size) do |batch|
            ids = batch.reject(&:never_expires?).map(&:id)
            deleted += where(id: ids).delete_all if ids.any?
          end
          deleted
        end

        private

        # Portable SQL (no database-specific date arithmetic): one created_at cutoff per distinct lifetime group
        def prune_candidates(now)
          default_refresh = Devise.api.config.refresh_token.expires_in.to_i
          scopes = lifetime_groups.map do |expires_in, refresh_snapshot, has_refresh|
            refresh_lifetime = has_refresh ? (refresh_snapshot || default_refresh) : 0
            cutoff = now - [expires_in.to_i, refresh_lifetime].max.seconds

            where(expires_in: expires_in, refresh_token_expires_in: refresh_snapshot)
              .where(has_refresh ? arel_table[:refresh_token].not_eq(nil) : arel_table[:refresh_token].eq(nil))
              .where(arel_table[:created_at].lt(cutoff))
          end
          scopes.reduce(:or) || none
        end

        def lifetime_groups
          has_refresh = Arel.sql('CASE WHEN refresh_token IS NULL THEN 0 ELSE 1 END')
          # expires_in NULL = a personal token that never expires: never a prune candidate
          where.not(expires_in: nil).distinct.pluck(:expires_in, :refresh_token_expires_in, has_refresh)
               .map do |expires_in, snapshot, flag|
            [expires_in, snapshot, flag.to_i == 1]
          end
        end
      end

      def never_expires?
        Devise.api.config.access_token.expires_in_infinite.call(resource_owner) ||
          (refresh_token.present? && Devise.api.config.refresh_token.expires_in_infinite.call(resource_owner))
      end
    end
  end
end
