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

  context "range queries" do
    let(:all_docs) do
      %w{n1 n2 n3 n4 n5 multi}.zip(["a", "b", "c", "d", "e", %w{0 c}]).map do |id, idx|
        ChefZero::Solr::SolrDoc.new({ "idx" => idx }, id)
      end
    end

    def ids_for(query)
      search_for(query).map { |doc| doc["X_CHEF_id_CHEF_X"].first }
    end

    it "excludes values below an inclusive lower bound" do
      expect(ids_for("idx:[b TO d]")).to eq %w{n2 n3 n4 multi}
    end

    it "excludes both bounds of an exclusive range" do
      expect(ids_for("idx:{b TO d}")).to eq %w{n3 multi}
    end

    it "handles an open upper bound" do
      expect(ids_for("idx:[d TO *]")).to eq %w{n4 n5}
    end

    it "matches a multi-valued field when any value is in range" do
      expect(ids_for("idx:[c TO c]")).to eq %w{n3 multi}
    end
  end
end
