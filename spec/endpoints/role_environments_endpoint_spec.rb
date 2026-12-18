require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::RoleEnvironmentsEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/environments", "name" => "prod")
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

  let(:role) { "role-#{rand(1 << 32).to_s(16)}" }

  context "with a role created without run_list or env_run_lists" do
    before :each do
      code, = request(:post, "/organizations/org/roles", "name" => role)
      expect(code).to eq "201"
    end

    it "GET /roles/NAME/environments lists only _default" do
      expect(request(:get, "/organizations/org/roles/#{role}/environments")).to eq [ "200", [ "_default" ] ]
    end

    it "GET /roles/NAME/environments/_default returns an empty run list" do
      expect(request(:get, "/organizations/org/roles/#{role}/environments/_default")).to eq [ "200", { "run_list" => [] } ]
    end

    it "GET /environments/_default/roles/NAME returns an empty run list" do
      expect(request(:get, "/organizations/org/environments/_default/roles/#{role}")).to eq [ "200", { "run_list" => [] } ]
    end

    it "GET /roles/NAME/environments/ENV returns a null run list for an environment the role does not name" do
      expect(request(:get, "/organizations/org/roles/#{role}/environments/prod")).to eq [ "200", { "run_list" => nil } ]
    end
  end

  context "with a role whose run lists use bare recipe names" do
    before :each do
      code, = request(:post, "/organizations/org/roles", "name" => role, "run_list" => [ "base" ],
        "env_run_lists" => { "prod" => [ "web", "role[db]" ] })
      expect(code).to eq "201"
    end

    it "GET /roles/NAME/environments/_default expands the run list" do
      expect(request(:get, "/organizations/org/roles/#{role}/environments/_default")).to eq [ "200", { "run_list" => [ "recipe[base]" ] } ]
    end

    it "GET /roles/NAME/environments/ENV expands the run list" do
      expect(request(:get, "/organizations/org/roles/#{role}/environments/prod")).to eq [ "200", { "run_list" => [ "recipe[web]", "role[db]" ] } ]
    end

    it "GET /environments/ENV/roles/NAME expands the run list" do
      expect(request(:get, "/organizations/org/environments/prod/roles/#{role}")).to eq [ "200", { "run_list" => [ "recipe[web]", "role[db]" ] } ]
    end
  end
end
