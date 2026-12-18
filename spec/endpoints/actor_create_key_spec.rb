require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "creating a client or user with create_key" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", { "name" => "org", "full_name" => "Org" })
    expect(code).to eq "201"
  end
  after :all do
    @server.stop
  end

  def request(method, path, body = nil, api_version = "1")
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => api_version)
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, JSON.parse(response.body)]
  end

  { "clients" => "/organizations/org/clients", "users" => "/users" }.each do |actors, root|
    [true, false].each do |create_key|
      it "does not store create_key: #{create_key} on #{actors}" do
        name = "#{actors}-#{rand(1 << 32).to_s(16)}"
        body = { "name" => name, "create_key" => create_key }
        body.merge!("username" => name, "display_name" => name, "email" => "#{name}@example.com", "password" => "secret") if actors == "users"
        code, created = request(:post, root, body)
        expect(code).to eq "201"
        expect(created.key?("chef_key")).to eq create_key

        %w{0 1}.each do |api_version|
          code, actor = request(:get, "#{root}/#{name}", nil, api_version)
          expect(code).to eq "200"
          expect(actor).not_to have_key("create_key")
        end
      end
    end
  end
end
