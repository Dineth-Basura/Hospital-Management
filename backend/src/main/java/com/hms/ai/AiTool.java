package com.hms.ai;

import com.hms.user.RoleName;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;

/**
 * A question the model may ask the server. Tools only read; there is deliberately none that changes anything.
 * An empty role set means the tool is for visitors of the public home page.
 */
record AiTool(String name, String description, Set<RoleName> roles, List<Param> params,
              Function<ToolArgs, Object> handler) {

    /** {@code sensitive} values (typed names) are left out of the audit log. */
    record Param(String name, String description, List<String> values, boolean required, boolean sensitive) {
        static Param text(String name, String description) {
            return new Param(name, description, null, false, false);
        }

        static Param person(String name, String description) {
            return new Param(name, description, null, false, true);
        }

        static Param choice(String name, String description, List<String> values) {
            return new Param(name, description, values, false, false);
        }

        Param must() {
            return new Param(name, description, values, true, sensitive);
        }
    }

    /** The shape Gemini expects in functionDeclarations. */
    Map<String, Object> declaration() {
        Map<String, Object> d = new LinkedHashMap<>();
        d.put("name", name);
        d.put("description", description);
        if (!params.isEmpty()) {
            Map<String, Object> properties = new LinkedHashMap<>();
            for (Param p : params) {
                Map<String, Object> s = new LinkedHashMap<>();
                s.put("type", "STRING");
                s.put("description", p.description());
                if (p.values() != null) {
                    s.put("enum", p.values());
                }
                properties.put(p.name(), s);
            }
            Map<String, Object> schema = new LinkedHashMap<>();
            schema.put("type", "OBJECT");
            schema.put("properties", properties);
            List<String> required = params.stream().filter(Param::required).map(Param::name).toList();
            if (!required.isEmpty()) {
                schema.put("required", required);
            }
            d.put("parameters", schema);
        }
        return d;
    }
}
