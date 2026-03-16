# frozen_string_literal: true

module JanetSandbox
  class Result
    attr_reader :visibility, :validation, :computed, :raw

    def initialize(visibility:, validation:, computed:, raw:)
      @visibility = normalize_keys(visibility)
      @validation = normalize_keys(validation)
      @computed   = normalize_keys(computed)
      @raw        = raw
    end

    # Is a specific field visible?
    # Returns true by default if not specified.
    #
    # @param field [String, Symbol] Field name
    # @return [Boolean]
    def visible?(field)
      @visibility.fetch(field.to_s, true)
    end

    # Get validation error for a field (nil if valid).
    #
    # @param field [String, Symbol] Field name
    # @return [String, nil]
    def error_for(field)
      @validation[field.to_s]
    end

    # Get computed value for a field.
    #
    # @param field [String, Symbol] Field name
    # @return [Object, nil]
    def value_for(field)
      @computed[field.to_s]
    end

    # Are there any validation errors?
    #
    # @return [Boolean]
    def valid?
      @validation.empty? || @validation.values.all?(&:nil?)
    end

    # Get all validation errors as a hash.
    #
    # @return [Hash<String, String>]
    def errors
      @validation.reject { |_, v| v.nil? }
    end

    # Get all hidden fields.
    #
    # @return [Array<String>]
    def hidden_fields
      @visibility.select { |_, v| v == false }.keys
    end

    # Get all visible fields (explicitly marked visible).
    #
    # @return [Array<String>]
    def visible_fields
      @visibility.select { |_, v| v == true }.keys
    end

    # Merge another result into this one (later result wins).
    #
    # @param other [Result] Result to merge
    # @return [Result] New merged result
    def merge(other)
      Result.new(
        visibility: @visibility.merge(other.visibility),
        validation: @validation.merge(other.validation),
        computed:   @computed.merge(other.computed),
        raw:        deep_merge_raw(@raw, other.raw)
      )
    end

    # Convert to a hash representation.
    #
    # @return [Hash]
    def to_h
      {
        visibility: @visibility,
        validation: @validation,
        computed:   @computed
      }
    end

    # Convert to JSON string.
    #
    # @return [String]
    def to_json(*)
      to_h.to_json
    end

    # Access raw result data by key.
    #
    # @param key [String, Symbol] Key to access
    # @return [Object]
    def [](key)
      if @raw.is_a?(Hash)
        @raw[key.to_sym] || @raw[key.to_s]
      else
        nil
      end
    end

    private

    def normalize_keys(hash)
      return {} unless hash.is_a?(Hash)

      hash.transform_keys(&:to_s)
    end

    def deep_merge_raw(h1, h2)
      return h2 unless h1.is_a?(Hash) && h2.is_a?(Hash)

      h1.merge(h2) do |_key, v1, v2|
        if v1.is_a?(Hash) && v2.is_a?(Hash)
          deep_merge_raw(v1, v2)
        else
          v2
        end
      end
    end
  end
end
