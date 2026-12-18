require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::DataBagItemEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/data", "name" => "bag")
    expect(code).to eq "201"
  end
  after :all do
    @server.stop
  end

  def request(method, path, body = nil)
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => "1")
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  let(:id) { "item#{rand(1 << 32).to_s(16)}" }
  let(:wrapped_response) do
    {
      "name" => "data_bag_item_bag_#{id}",
      "json_class" => "Chef::DataBagItem",
      "chef_type" => "data_bag_item",
      "data_bag" => "bag",
      "raw_data" => { "id" => id, "k" => "v" },
    }
  end

  {
    "plain" => ->(id) { { "id" => id, "k" => "v" } },
    "wrapped" => ->(id) { { "json_class" => "Chef::DataBagItem", "raw_data" => { "id" => id, "k" => "v" } } },
  }.each do |form, body|
    context "an item created in #{form} form" do
      before :each do
        code, = request(:post, "/organizations/org/data/bag", body.call(id))
        expect(code).to eq "201"
      end

      it "is returned wrapped, with name, chef_type and data_bag, by DELETE" do
        expect(request(:delete, "/organizations/org/data/bag/#{id}")).to eq [ "200", wrapped_response ]
      end

      it "is returned wrapped, with name, chef_type and data_bag, by search" do
        code, body = request(:get, "/organizations/org/search/bag?q=id:#{id}")
        expect(code).to eq "200"
        expect(body["rows"]).to eq [ wrapped_response ]
      end
    end
  end

  it "fills in the id from the URL when an item stored in wrapped form has none" do
    code, = request(:post, "/organizations/org/data/bag", "id" => id)
    expect(code).to eq "201"
    code, = request(:put, "/organizations/org/data/bag/#{id}", "json_class" => "Chef::DataBagItem", "raw_data" => { "k" => "v" })
    expect(code).to eq "200"
    expect(request(:delete, "/organizations/org/data/bag/#{id}")).to eq [ "200", wrapped_response ]
  end
end
