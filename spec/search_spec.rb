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

  context "nested attributes" do
    let(:all_docs) do
      [ChefZero::Solr::SolrDoc.new({ "languages" => { "ruby" => { "version" => "3.4" } } }, "with_ruby"),
       ChefZero::Solr::SolrDoc.new({ "languages" => { "python" => { "version" => "3.12" } } }, "with_python")]
    end

    def ids_for(query)
      search_for(query).map { |doc| doc["X_CHEF_id_CHEF_X"].first }
    end

    it "indexes a nested key as a value of its parent path" do
      expect(ids_for("languages_ruby:*")).to eq %w{with_ruby}
      expect(ids_for("languages_ruby:version")).to eq %w{with_ruby}
      expect(ids_for("languages:ruby")).to eq %w{with_ruby}
      expect(ids_for("ruby:version")).to eq %w{with_ruby}
    end

    it "indexes leaf values under the full path and the leaf key" do
      expect(ids_for("languages_ruby_version:3.4")).to eq %w{with_ruby}
      expect(ids_for("version:3.4")).to eq %w{with_ruby}
    end

    it "does not index a serialized hash as a value" do
      expect(ids_for("languages:version")).to eq []
      expect(ids_for("languages_ruby:3.4")).to eq []
    end
  end
end
