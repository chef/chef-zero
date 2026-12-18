require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::OrganizationUserEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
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

  def group(name)
    request(:get, "/organizations/org/groups/#{name}")[1]
  end

  def members
    request(:get, "/organizations/org/users")[1].map { |u| u["user"]["username"] }
  end

  context "DELETE /organizations/ORG/users/NAME" do
    let(:name) { "user-#{rand(1 << 32).to_s(16)}" }
    let(:path) { "/organizations/org/users/#{name}" }

    before :each do
      code, = request(:post, "/users", "username" => name, "display_name" => name,
        "first_name" => "First", "last_name" => "Last",
        "email" => "#{name}@example.com", "password" => "secret")
      expect(code).to eq "201"
      code, = request(:post, "/organizations/org/users", "username" => name)
      expect(code).to eq "201"
      expect(group("users")["users"]).to include(name)
    end

    it "returns the user's record" do
      code, body = request(:delete, path)
      expect(code).to eq "200"
      expect(body["username"]).to eq name
      expect(body["email"]).to eq "#{name}@example.com"
      expect(body["first_name"]).to eq "First"
      expect(body["last_name"]).to eq "Last"
      expect(body["display_name"]).to eq name
      expect(body).not_to have_key("password")
    end

    it "removes the user from the org's users group" do
      expect(request(:delete, path)[0]).to eq "200"
      expect(members).not_to include(name)
      users = group("users")
      expect(users["users"]).not_to include(name)
      expect(users["actors"]).not_to include(name)
    end

    it "refuses to remove a member of the admins group" do
      admins = group("admins")
      code, = request(:put, "/organizations/org/groups/admins",
        "groupname" => "admins",
        "actors" => { "users" => admins["users"] + [name], "clients" => admins["clients"], "groups" => admins["groups"] })
      expect(code).to eq "200"

      code, body = request(:delete, path)
      expect(code).to eq "403"
      expect(body["error"]).to eq "Please remove #{name} from this organization's admins group before removing him or her from the organization."
      expect(members).to include(name)
      expect(group("users")["users"]).to include(name)

      code, = request(:put, "/organizations/org/groups/admins",
        "groupname" => "admins",
        "actors" => { "users" => admins["users"], "clients" => admins["clients"], "groups" => admins["groups"] })
      expect(code).to eq "200"
      expect(request(:delete, path)[0]).to eq "200"
      expect(members).not_to include(name)
    end
  end
end
