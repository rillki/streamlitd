/// Built by run-tests.sh without dub versions: registerApi still registers the routes, but no
/// OpenAPI generator or Swagger UI is compiled in, and neither are Plotly or Leaflet. Only the
/// icons the app names with icon! are added to the built-in set.
import streamlitd;
import vibe.web.rest;

@path("/api")
interface PingApi
{
@safe:
	@path("/ping") @method(HTTPMethod.GET) @apiDoc("Ping")
	string ping();
}

class Ping : PingApi
{
	string ping() @safe { return "pong"; }
}

static assert(!apiDocsCompiledIn, "the API docs are built in without the StreamlitdApiDocs version");

void routes(URLRouter r) { r.registerApi(new Ping); }

void app(St st)
{
	st.write("a default build");
	st.button("Launch", icon: icon!":material/factory:");
}

mixin StreamlitMain!(app, routes);
