require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "association request endpoints" do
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
      "X-Ops-Server-API-Version" => "1",
      "X-Ops-UserId" => "pivotal")
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  let(:name) { "user-#{rand(1 << 32).to_s(16)}" }
  let(:id) { "#{name}-org" }
  let(:invitation) do
    {
      "id" => id,
      "orgname" => "org",
      "username" => name,
      "organization" => { "deprecated" => true, "name" => "org" },
      "user" => "deprecated",
      "organization_admin_actor_id" => "deprecated",
    }
  end

  before :each do
    code, = request(:post, "/users", "username" => name, "display_name" => name,
      "first_name" => "First", "email" => "#{name}@example.com", "password" => "secret")
    expect(code).to eq "201"
  end

  def invite
    request(:post, "/organizations/org/association_requests", "user" => name)
  end

  it "POST /organizations/ORG/association_requests describes the invitation" do
    code, body = invite
    expect(code).to eq "201"
    expect(body).to eq(
      "uri" => "#{@server.url}/organizations/org/association_requests/#{id}",
      "organization_user" => { "username" => "pivotal" },
      "organization" => { "name" => "org" },
      "user" => { "email" => "#{name}@example.com", "first_name" => "First" }
    )
  end

  it "DELETE /organizations/ORG/association_requests/ID returns the invitation" do
    invite
    code, body = request(:delete, "/organizations/org/association_requests/#{id}")
    expect(code).to eq "200"
    expect(body).to eq invitation
  end

  %w{accept reject}.each do |response|
    it "PUT /users/NAME/association_requests/ID with #{response} returns the invitation" do
      invite
      code, body = request(:put, "/users/#{name}/association_requests/#{id}", "response" => response)
      expect(code).to eq "200"
      expect(body).to eq invitation
    end
  end
end
