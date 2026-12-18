module ChefZero
  module Solr
    module Query
      # A list of clauses, each required (:must), optional (:should) or
      # prohibited (:must_not), matched the way Lucene's BooleanQuery is: every
      # required clause must match and no prohibited clause may match. When
      # there are no required clauses, at least one optional clause must match.
      # A query with only prohibited clauses matches everything else, as it
      # does in Elasticsearch and OpenSearch.
      class BooleanQuery
        def initialize(clauses)
          @clauses = clauses
        end

        attr_reader :clauses

        def to_s
          "(#{clauses.map { |occur, query| "#{occur}:#{query}" }.join(" ")})"
        end

        def matches_doc?(doc)
          matches? { |query| query.matches_doc?(doc) }
        end

        def matches_values?(values)
          matches? { |query| query.matches_values?(values) }
        end

        private

        def matches?
          required = clauses.select { |occur, _| occur == :must }.map(&:last)
          optional = clauses.select { |occur, _| occur == :should }.map(&:last)
          prohibited = clauses.select { |occur, _| occur == :must_not }.map(&:last)

          return false if prohibited.any? { |query| yield(query) }
          return false unless required.all? { |query| yield(query) }
          return true unless required.empty? && !optional.empty?

          optional.any? { |query| yield(query) }
        end
      end
    end
  end
end
