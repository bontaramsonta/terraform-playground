import { z } from "zod";

const Event = z.object({ name: z.string().min(1) });

export const handler = async (event) => {
  const result = Event.safeParse(event);
  if (!result.success) {
    return { ok: false, issues: result.error.issues };
  }
  return { ok: true, greeting: `hello, ${result.data.name}` };
};
