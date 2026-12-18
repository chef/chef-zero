require "chef_zero/solr/solr_parser"
require "chef_zero/solr/solr_doc"

describe ChefZero::Solr::SolrParser do
  let(:all_docs) do
    docs = []
    [{ "foo" => "a" },
     { "foo" => "d" }].each_with_index do |h, i|
       docs.push ChefZero::Solr::SolrDoc.new(h, i)
     end
    docs
  end

  def search_for(query)
    q = ChefZero::Solr::SolrParser.new(query).parse
    all_docs.select { |doc| q.matches_doc?(doc) }
  end

  it "handles terms" do
    search_for("foo:d").size.should eq(1)
  end

  it "handles ranges" do
    search_for("foo:[a TO c]").size.should eq(1)
  end

  it "handles -" do
    search_for("-foo:a").size.should eq(1)
  end

  it "handles wildcard ranges" do
    search_for("foo:[* TO c]").size.should eq(1)
    search_for("foo:[c TO *]").size.should eq(1)
    search_for("foo:[* TO *]").size.should eq(2)
  end

  context "boolean operators" do
    let(:all_docs) do
      (1..4).map { |i| ChefZero::Solr::SolrDoc.new({ "tag" => "x", "idx" => i.to_s }, "n#{i}") }
    end

    def ids_for(query)
      search_for(query).map { |doc| doc["X_CHEF_id_CHEF_X"].first }
    end

    it "excludes a NOT clause that follows a term with no operator" do
      expect(ids_for("tag:x NOT idx:2")).to eq %w{n1 n3 n4}
      expect(ids_for("tag:x -idx:2")).to eq %w{n1 n3 n4}
      expect(ids_for("tag:x AND NOT idx:1 NOT idx:2")).to eq %w{n3 n4}
      expect(ids_for("(idx:1 NOT idx:1)")).to eq []
    end

    it "excludes a NOT clause joined with OR" do
      expect(ids_for("tag:x OR NOT idx:1")).to eq %w{n2 n3 n4}
      expect(ids_for("tag:x AND (idx:1 OR NOT idx:2)")).to eq %w{n1}
    end

    it "requires both sides of AND and makes the other clauses optional" do
      expect(ids_for("tag:x AND idx:1 OR idx:2")).to eq %w{n1}
      expect(ids_for("idx:1 OR idx:2 AND tag:x")).to eq %w{n2}
      expect(ids_for("tag:x AND idx:1 OR tag:x AND idx:2")).to eq []
      expect(ids_for("(tag:x AND idx:1) OR (tag:x AND idx:2)")).to eq %w{n1 n2}
    end

    it "treats && and || as AND and OR" do
      expect(ids_for("tag:x && idx:1")).to eq %w{n1}
      expect(ids_for("tag:x && (idx:1 || idx:2)")).to eq %w{n1 n2}
    end

    it "requires a clause marked with +" do
      expect(ids_for("idx:1 +idx:2")).to eq %w{n2}
    end

    it "matches everything but the excluded documents for a purely negative query" do
      expect(ids_for("NOT idx:1")).to eq %w{n2 n3 n4}
      expect(ids_for("tag:x AND (-idx:1 -idx:2)")).to eq %w{n3 n4}
    end

    it "ignores boosts" do
      expect(ids_for("idx:1^2 OR idx:2")).to eq %w{n1 n2}
    end
  end
end
