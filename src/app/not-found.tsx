import Link from "next/link";
import { buttonVariants } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";

export default function NotFoundPage() {
  return (
    <main className="bg-background flex min-h-screen items-center justify-center px-4 py-12">
      <Card className="w-full max-w-md">
        <CardHeader>
          <CardTitle>Page Not Found</CardTitle>
          <CardDescription>
            The requested route does not exist in this environment.
          </CardDescription>
        </CardHeader>
        <CardContent className="flex justify-end">
          <Link href="/" className={buttonVariants({ variant: "outline" })}>
            Return Home
          </Link>
        </CardContent>
      </Card>
    </main>
  );
}
