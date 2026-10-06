// Shared by the API functions: a JSON reply, and reading a request's JSON body.
export const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  })

export async function body<T>(request: Request): Promise<T> {
  return (await request.json()) as T
}
