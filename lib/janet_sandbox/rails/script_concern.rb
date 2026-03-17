# frozen_string_literal: true

module JanetSandbox
  module Rails
    # A concern for models that store Janet scripts.
    #
    # Include in your model:
    #
    #   class ScriptRule < ApplicationRecord
    #     include JanetSandbox::Rails::ScriptConcern
    #
    #     # Optionally specify DSLs to use for this model
    #     janet_dsls :form_helpers, :validation_helpers
    #
    #     # Optionally change the source field (default: :janet_source)
    #     janet_source_field :script_body
    #   end
    #
    module ScriptConcern
      extend ActiveSupport::Concern

      included do
        class_attribute :_janet_dsls, default: []
        class_attribute :_janet_source_field, default: :janet_source

        validate :janet_source_compiles
      end

      class_methods do
        # Specify which DSLs to use when evaluating scripts from this model.
        #
        # @param dsl_names [Array<Symbol>] DSL names to use
        def janet_dsls(*dsl_names)
          self._janet_dsls = dsl_names.map(&:to_sym)
        end

        # Specify the field that contains the Janet source code.
        #
        # @param field_name [Symbol] Field name (default: :janet_source)
        def janet_source_field(field_name)
          self._janet_source_field = field_name.to_sym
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
          source: send(self.class._janet_source_field),
          context: context,
          dsls: effective_dsls.any? ? effective_dsls : nil
        )
      end

      private

      # Validate that the Janet source compiles
      def janet_source_compiles
        source_field = self.class._janet_source_field
        source = send(source_field)
        return if source.blank?

        evaluate({}, dsls: self.class._janet_dsls)
      rescue JanetSandbox::EvaluationError => e
        errors.add(source_field, "has a syntax or evaluation error: #{e.janet_error}")
      rescue JanetSandbox::TimeoutError
        errors.add(source_field, "exceeded execution time limit during validation")
      rescue JanetSandbox::Error => e
        errors.add(source_field, "failed sandbox validation: #{e.message}")
      end
    end
  end
end
