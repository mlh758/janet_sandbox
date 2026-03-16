# frozen_string_literal: true

module JanetSandbox
  module Rails
    # A generic concern for models that store Janet scripts.
    # Unlike the original FormRuleConcern, this doesn't assume
    # any particular DSL or result structure.
    #
    # Include in your model:
    #
    #   class ScriptRule < ApplicationRecord
    #     include JanetSandbox::Rails::ScriptConcern
    #
    #     # Optionally specify DSLs to use for this model
    #     janet_dsls :form_helpers, :validation_helpers
    #   end
    #
    # Expected schema (minimum):
    #   - janet_source: text
    #   - active: boolean (optional, for scoping)
    #   - priority: integer (optional, for ordering)
    module ScriptConcern
      extend ActiveSupport::Concern

      included do
        validates :janet_source, presence: true
        validate :janet_source_compiles

        scope :active,  -> { where(active: true) } if column_names.include?("active")
        scope :ordered, -> { order(priority: :asc) } if column_names.include?("priority")

        class_attribute :_janet_dsls, default: []
      end

      class_methods do
        # Specify which DSLs to use when evaluating scripts from this model.
        #
        # @param dsl_names [Array<Symbol>] DSL names to use
        def janet_dsls(*dsl_names)
          self._janet_dsls = dsl_names.map(&:to_sym)
        end

        # Evaluate all scripts and merge results.
        #
        # @param scripts [ActiveRecord::Relation] Scripts to evaluate
        # @param context [Hash] Context to pass to scripts
        # @param dsls [Array<Symbol>, nil] Override DSLs (nil uses model default)
        # @return [Result] Merged result
        def evaluate_all(scripts, context:, dsls: nil)
          effective_dsls = dsls || _janet_dsls

          # Apply scopes if available
          scripts = scripts.active if scripts.respond_to?(:active)
          scripts = scripts.ordered if scripts.respond_to?(:ordered)

          results = scripts.filter_map do |script|
            script.evaluate(context, dsls: effective_dsls)
          rescue JanetSandbox::Error => e
            ::Rails.logger.warn(
              "JanetSandbox script #{script.id} failed: #{e.message}"
            )
            nil
          end

          results.reduce { |merged, r| merged.merge(r) } ||
            JanetSandbox::Result.new(
              visibility: {}, validation: {}, computed: {}, raw: {}
            )
        end
      end

      # Evaluate this script.
      #
      # @param context [Hash] Context to pass to the script
      # @param dsls [Array<Symbol>, nil] Override DSLs
      # @return [Result]
      def evaluate(context, dsls: nil)
        effective_dsls = dsls || self.class._janet_dsls

        JanetSandbox.evaluate(
          source: janet_source,
          context: context,
          dsls: effective_dsls.any? ? effective_dsls : nil
        )
      end

      private

      # Validate that the Janet source at least compiles
      def janet_source_compiles
        return if janet_source.blank?

        test_ctx = {}
        evaluate(test_ctx, dsls: self.class._janet_dsls)
      rescue JanetSandbox::EvaluationError => e
        errors.add(:janet_source, "has a syntax or evaluation error: #{e.janet_error}")
      rescue JanetSandbox::TimeoutError
        errors.add(:janet_source, "exceeded execution time limit during validation")
      rescue JanetSandbox::Error => e
        errors.add(:janet_source, "failed sandbox validation: #{e.message}")
      end
    end
  end
end
