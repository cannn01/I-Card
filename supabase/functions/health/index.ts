Deno.serve((request) => {
  const headers = { "Cache-Control": "no-store" };

  if (request.method !== "GET") {
    return new Response(null, {
      status: 405,
      headers: { ...headers, Allow: "GET" },
    });
  }

  return Response.json({ service: "icard", status: "ok" }, { headers });
});
