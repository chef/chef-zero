require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "openssl"
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::ActorsEndpoint do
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
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  { "clients" => "/organizations/org/clients", "users" => "/users" }.each do |actors, root|
    context "POST #{root} with a public_key under API v1" do
      let(:name) { "#{actors}-#{rand(1 << 32).to_s(16)}" }
      let(:public_key) { OpenSSL::PKey::RSA.new(2048).public_key.to_pem }

      before :each do
        body = { "name" => name, "public_key" => public_key }
        body.merge!("username" => name, "display_name" => name, "email" => "#{name}@example.com", "password" => "secret") if actors == "users"
        @code, @body = request(:post, root, body)
      end

      it "returns the key as chef_key" do
        expect(@code).to eq "201"
        expect(@body["chef_key"]).to include("name" => "default", "public_key" => public_key, "expiration_date" => "infinity")
        expect(@body["chef_key"]).not_to have_key("private_key")
      end

      it "stores the key as the default key" do
        expect(request(:get, "#{root}/#{name}/keys/default")[1]).to include("public_key" => public_key)
        expect(request(:get, "#{root}/#{name}/keys")[1].map { |k| k["name"] }).to eq %w{default}
        expect(request(:get, "#{root}/#{name}", nil, "0")[1]["public_key"]).to eq public_key
      end
    end
  end
end
