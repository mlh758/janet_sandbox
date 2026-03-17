# frozen_string_literal: true

module JanetSandbox
  class Result
    attr_reader :raw

    def initialize(raw:)
      @raw = raw
    end

    # Convert to a hash representation.
    #
    # @return [Hash, Object] The raw result
    def to_h
      @raw.is_a?(Hash) ? @raw : { value: @raw }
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
        sym_key = key.to_sym
        @raw.key?(sym_key) ? @raw[sym_key] : @raw[key.to_s]
      else
        nil
      end
    end
  end
end
