module ChefZero
  module Solr
    # This does what expander does, flattening the json doc into keys and values
    # so that solr can search them.
    class SolrDoc
      def initialize(json, id)
        @json = json
        @id = id
      end

      def [](key)
        matching_values { |match_key| match_key == key }
      end

      def matching_values(&block)
        result = []
        expand([], @json) do |key, value|
          if yield(key)
            result << value.to_s
          end
        end
        # Handle manufactured value(s)
        if yield("X_CHEF_id_CHEF_X")
          result << @id.to_s
        end

        result.uniq
      end

      private

      # Mirrors erchef's chef_index_expand: a leaf value is indexed under its
      # full key path joined with "_" and under its own key, and every hash key
      # is also indexed as a value of its parent path, so languages_ruby:* finds
      # nodes with any languages.ruby attribute. Hashes and arrays themselves
      # are not indexed as values.
      def expand(path, value, &block)
        case value
        when Hash
          value.each_pair do |child_key, child_value|
            add_key_value(path, child_key.to_s, &block)
            expand(path + [child_key.to_s], child_value, &block)
          end
        when Array
          value.each { |child_value| expand(path, child_value, &block) }
        else
          add_key_value(path, value.to_s, &block)
        end
      end

      def add_key_value(path, value)
        return if path.empty?

        yield(path.join("_"), value)
        yield(path.last, value) if path.size > 1
      end
    end
  end
end
