class ApiGatewayStagePrefixMiddleware:
    def __init__(self, app, prefix: str = ""):
        self.app = app
        self.prefix = prefix.rstrip("/")
        self.prefix_bytes = self.prefix.encode("ascii")

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http" or not self.prefix:
            await self.app(scope, receive, send)
            return

        path = scope.get("path", "")
        raw_path = scope.get("raw_path")

        if not (path == self.prefix or path.startswith(self.prefix + "/")):
            await self.app(scope, receive, send)
            return

        # If raw_path exists, it must agree with the path prefix.
        # Otherwise, leave the original scope untouched.
        if raw_path is not None:
            if not isinstance(raw_path, bytes):
                await self.app(scope, receive, send)
                return

            if not (
                raw_path == self.prefix_bytes
                or raw_path.startswith(self.prefix_bytes + b"/")
            ):
                await self.app(scope, receive, send)
                return

        updated_scope = dict(scope)
        updated_scope["path"] = path[len(self.prefix) :] or "/"

        if raw_path is not None:
            updated_scope["raw_path"] = raw_path[len(self.prefix_bytes) :] or b"/"

        await self.app(updated_scope, receive, send)
